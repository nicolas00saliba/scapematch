import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/providers/repositories.dart';
import 'package:scapematch_parceiro/features/partner/domain/pagbank_signup.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PagbankSignupException implements Exception {
  const PagbankSignupException(this.code);

  final String code;
}

class PagbankSignupCreated {
  const PagbankSignupCreated({required this.accountStatus, this.accountId});

  final String accountStatus;
  final String? accountId;
}

abstract class PagbankSignupRepository {
  Future<PagbankSignupView> load(String venueId);

  /// Modo A. Não recebe documento, endereço nem contato.
  Future<void> guide({
    required String venueId,
    required String documentKind,
    required String businessCategory,
  });

  Future<PagbankSignupCreated> create(String venueId, PagbankSignupDraft draft);

  /// [reconnect] só renova a autorização da conta que já está ligada.
  Future<Uri> connect(String venueId, {bool reconnect = false});

  /// A conta da casa, lida do servidor a cada abertura.
  Future<PagbankAccountView> account(String venueId);

  /// Único caminho para trocar de conta: desconectar e conectar de novo.
  Future<void> disconnect(String venueId);
}

/// O que o servidor guarda por casa. Dois repositórios com o mesmo servidor
/// são dois aparelhos ou logins da mesma casa.
class MemoryPagbankServer {
  PagbankAccountView account = PagbankAccountView.none;
  String? _accountId;
  bool moneyInFlight = false;

  /// O retorno do PagBank Connect. Conta diferente da atual é recusada.
  void link({
    required String accountId,
    String houseName = 'Casa de Teste',
    String? documentKind = 'cnpj',
    String? documentMasked = '**.***.***/****-81',
  }) {
    final current = _accountId;
    if (current != null && current != accountId) {
      throw const PagbankSignupException('pagbank_account_exists');
    }
    _accountId = accountId;
    account = PagbankAccountView(
      connected: true,
      houseName: houseName,
      accountLast4: accountId.substring(accountId.length - 4),
      documentKind: documentKind,
      documentMasked: documentMasked,
      canDisconnect: !moneyInFlight,
    );
  }
}

class MemoryPagbankSignupRepository implements PagbankSignupRepository {
  MemoryPagbankSignupRepository({
    this.apiEnabled = false,
    this.signup,
    this.createError,
    MemoryPagbankServer? server,
  }) : server = server ?? MemoryPagbankServer();

  final MemoryPagbankServer server;
  bool apiEnabled;
  PagbankSignupRow? signup;
  PagbankSignupException? createError;
  final List<String> guides = [];
  final List<PagbankSignupDraft> created = [];
  Uri connectUri = Uri.parse('https://connect.pagbank.com.br/oauth2/authorize');

  @override
  Future<PagbankSignupView> load(String venueId) async {
    return PagbankSignupView(apiEnabled: apiEnabled, signup: signup);
  }

  @override
  Future<void> guide({
    required String venueId,
    required String documentKind,
    required String businessCategory,
  }) async {
    if (apiEnabled) throw const PagbankSignupException('modo_api');
    guides.add('$venueId:$documentKind:$businessCategory');
    signup = PagbankSignupRow(
      mode: 'manual',
      documentKind: documentKind,
      businessCategory: businessCategory,
      accountStatus: 'guided',
    );
  }

  @override
  Future<PagbankSignupCreated> create(
    String venueId,
    PagbankSignupDraft draft,
  ) async {
    if (!apiEnabled) throw const PagbankSignupException('api_indisponivel');
    final failure = createError;
    if (failure != null) throw failure;
    created.add(draft);
    return const PagbankSignupCreated(
      accountId: 'ACCO_F74B8490-77C0-4F9C-88EA-E98735B4CB36',
      accountStatus: 'pending_activation',
    );
  }

  @override
  Future<Uri> connect(String venueId, {bool reconnect = false}) async {
    if (server.account.connected && !reconnect) {
      throw const PagbankSignupException('pagbank_account_exists');
    }
    return connectUri;
  }

  @override
  Future<PagbankAccountView> account(String venueId) async {
    final current = server.account;
    if (!current.connected) return current;
    return PagbankAccountView(
      connected: true,
      houseName: current.houseName,
      bank: current.bank,
      accountLast4: current.accountLast4,
      documentKind: current.documentKind,
      documentMasked: current.documentMasked,
      canDisconnect: !server.moneyInFlight,
    );
  }

  @override
  Future<void> disconnect(String venueId) async {
    if (server.moneyInFlight) {
      throw const PagbankSignupException('pagbank_in_flight');
    }
    server.account = PagbankAccountView.none;
    server._accountId = null;
  }
}

class SupabasePagbankSignupRepository implements PagbankSignupRepository {
  @override
  Future<PagbankSignupView> load(String venueId) async {
    try {
      final raw = await scapeSupabase.rpc(
        'pagbank_signup_for_venue',
        params: {'p_venue_id': venueId},
      );
      return PagbankSignupView.fromJson(raw);
    } on PostgrestException catch (error) {
      throw PagbankSignupException(signupErrorCode(error.message));
    }
  }

  @override
  Future<void> guide({
    required String venueId,
    required String documentKind,
    required String businessCategory,
  }) async {
    try {
      await scapeSupabase.rpc(
        'record_pagbank_signup_guide',
        params: {
          'p_venue_id': venueId,
          'p_document_kind': documentKind,
          'p_business_category': businessCategory,
        },
      );
    } on PostgrestException catch (error) {
      throw PagbankSignupException(signupErrorCode(error.message));
    }
  }

  @override
  Future<PagbankSignupCreated> create(
    String venueId,
    PagbankSignupDraft draft,
  ) async {
    try {
      final response = await scapeSupabase.functions.invoke(
        'pagbank-signup',
        body: draft.toCreateJson(venueId),
      );
      return _created(response.data);
    } on FunctionException catch (error) {
      throw PagbankSignupException(signupFailureCode(error.details));
    }
  }

  @override
  Future<PagbankAccountView> account(String venueId) async {
    try {
      final raw = await scapeSupabase.rpc(
        'venue_pagbank_account_view',
        params: {'p_venue_id': venueId},
      );
      return PagbankAccountView.fromJson(raw);
    } on PostgrestException catch (error) {
      throw PagbankSignupException(signupErrorCode(error.message));
    }
  }

  @override
  Future<void> disconnect(String venueId) async {
    try {
      final response = await scapeSupabase.functions.invoke(
        'pagbank-disconnect',
        body: {'venue_id': venueId},
      );
      final data = response.data;
      if (data is Map && data['error'] != null) {
        throw PagbankSignupException(signupErrorCode('${data['error']}'));
      }
      if (data is! Map || data['disconnected'] != true) {
        throw const PagbankSignupException('erro');
      }
    } on FunctionException catch (error) {
      throw PagbankSignupException(signupErrorCode('${error.details ?? ''}'));
    }
  }

  @override
  Future<Uri> connect(String venueId, {bool reconnect = false}) async {
    try {
      final response = await scapeSupabase.functions.invoke(
        'provision-venue-wallet',
        body: {'venue_id': venueId, if (reconnect) 'reconnect': true},
      );
      final data = response.data;
      if (data is Map && data['error'] != null) {
        throw PagbankSignupException(signupErrorCode('${data['error']}'));
      }
      final url = data is Map ? data['connect_url'] : null;
      final uri = url is String ? Uri.tryParse(url) : null;
      if (uri != null && uri.scheme == 'https') return uri;
      throw const PagbankSignupException('connect');
    } on FunctionException catch (error) {
      throw PagbankSignupException(signupErrorCode('${error.details ?? ''}'));
    }
  }
}

PagbankSignupCreated _created(Object? data) {
  if (data is! Map) throw const PagbankSignupException('erro');
  final error = data['error']?.toString();
  if (error != null && error.isNotEmpty) {
    throw PagbankSignupException(signupFailureCode(data));
  }
  final account = data['account_id']?.toString();
  final status = data['account_status']?.toString() ?? '';
  if (status == 'pending_activation' &&
      account != null &&
      account.startsWith('ACCO_')) {
    return PagbankSignupCreated(accountId: account, accountStatus: status);
  }
  throw const PagbankSignupException('erro');
}

String signupFailureCode(Object? details) {
  if (details is Map) {
    final error = details['error']?.toString() ?? '';
    final field = details['field']?.toString() ?? '';
    if (error == 'pagbank_campo') {
      return field.isEmpty ? 'pagbank_campo' : 'pagbank_campo_$field';
    }
    if (error.isNotEmpty) return signupErrorCode(error);
  }
  final text = details?.toString() ?? '';
  final fieldMatch = RegExp(
    r'pagbank_campo[^A-Za-z0-9_]*field[^A-Za-z0-9_]*([a-z_]+)',
  ).firstMatch(text);
  if (text.contains('pagbank_campo') && fieldMatch != null) {
    return 'pagbank_campo_${fieldMatch.group(1)}';
  }
  return signupErrorCode(text);
}

String signupErrorCode(String message) {
  for (final code in const [
    'pagbank_cadastro_indisponivel',
    'pagbank_campo_cpf_responsavel',
    'pagbank_campo_responsavel',
    'pagbank_campo_nascimento',
    'pagbank_campo_categoria',
    'pagbank_campo_endereco',
    'pagbank_campo_celular',
    'pagbank_campo_documento',
    'pagbank_campo_email',
    'pagbank_campo_razao',
    'pagbank_campo_termos',
    'pagbank_campo_mae',
    'pagbank_campo',
    'atualizar_pagina',
    'pagbank_account_in_use',
    'pagbank_account_changed',
    'pagbank_account_exists',
    'pagbank_account_mismatch',
    'pagbank_in_flight',
    'api_indisponivel',
    'modo_api',
    'conta_existente',
    'conta_criada',
    'conta_email',
    'pagbank_resposta',
    'pagbank_unavailable',
    'pagbank_connect',
    'cpf_responsavel',
    'documento',
    'razao',
    'endereco',
    'responsavel',
    'mae',
    'nascimento',
    'celular',
    'email',
    'categoria',
    'termos',
    'ip',
    'mfa_enroll',
    'mfa',
    'not owner',
    'casa',
  ]) {
    if (message.contains(code)) return code;
  }
  return 'erro';
}

final pagbankSignupRepositoryProvider = Provider<PagbankSignupRepository>((
  ref,
) {
  if (ref.watch(backendPlanProvider).connectsSupabase) {
    return SupabasePagbankSignupRepository();
  }
  return MemoryPagbankSignupRepository();
});
