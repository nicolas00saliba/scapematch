import 'package:dominio/dominio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/mode/app_mode.dart';
import 'package:scapematch/core/observability/sentry_user.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/core/ui/pull_to_refresh.dart';
import 'package:scapematch/features/auth/data/auth_messages.dart';
import 'package:scapematch/features/catalog/data/fake_catalog_repository.dart';
import 'package:scapematch/features/groups/data/fake_group_repository.dart';
import 'package:scapematch_parceiro/features/partner/data/partner_account_loader.dart';
import 'package:scapematch_parceiro/features/partner/data/partner_repository.dart';
import 'package:scapematch_parceiro/features/partner/data/supabase_partner_repository.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_account.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_snapshot.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch/providers/repositories.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A casa não abriu. A tela mostra "Tentar de novo" em vez do spinner.
const partnerSessionFailed = 'error';

typedef LoadPartnerAccount = Future<PartnerAccount?> Function({
  String? preferVenueId,
});

final partnerAccountLoadProvider = Provider<LoadPartnerAccount>(
  (ref) => loadPartnerAccount,
);

/// Sessão do Auth usada pelo painel. Os testes trocam por uma falsa.
class PartnerAuthGateway {
  const PartnerAuthGateway();

  String? get userId {
    if (!scapeSupabaseReady) return null;
    return scapeSupabase.auth.currentUser?.id;
  }

  String? get email {
    if (!scapeSupabaseReady) return null;
    return scapeSupabase.auth.currentUser?.email;
  }

  Stream<AuthState> get onAuthStateChange {
    if (!scapeSupabaseReady) return const Stream.empty();
    return scapeSupabase.auth.onAuthStateChange;
  }

  Future<void> signInWithPassword({
    required String email,
    required String password,
  }) {
    return scapeSupabase.auth.signInWithPassword(
      email: email,
      password: password,
    );
  }

  Future<void> signOut({SignOutScope scope = SignOutScope.local}) {
    return scapeSupabase.auth.signOut(scope: scope);
  }

  /// Espelha `auth.currentSession != null`.
  bool get hasCurrentSession {
    if (!scapeSupabaseReady) return false;
    return scapeSupabase.auth.currentSession != null;
  }
}

final partnerAuthGatewayProvider = Provider<PartnerAuthGateway>(
  (ref) => const PartnerAuthGateway(),
);

typedef SavePartnerVenuePreference = Future<void> Function(
  String userId,
  String venueId,
);

final partnerVenuePreferenceProvider = Provider<SavePartnerVenuePreference>(
  (ref) => writePartnerVenuePreference,
);

/// Rede ou 5xx ao renovar o token. A sessão local continua válida.
bool partnerAuthRetryable(Object error) {
  if (error is AuthRetryableFetchException) return true;
  if (error is! AuthException) return false;
  final status = int.tryParse(error.statusCode ?? '');
  return status != null && status >= 500;
}

/// Falha clara de autenticação: vale mesmo com a sessão do Auth ainda viva.
bool partnerAuthFailure(Object error) {
  if (partnerAuthRetryable(error)) return false;
  if (error is AuthException) return true;
  if (error is PostgrestException) {
    final code = error.code;
    if (code == 'PGRST301' || code == 'PGRST303' || code == '401') {
      return true;
    }
    final text = error.message.toLowerCase();
    if (text.contains('jwt') &&
        (text.contains('expired') || text.contains('invalid'))) {
      return true;
    }
  }
  if (error is FunctionException && error.status == 401) return true;
  return error.toString().toLowerCase().contains('refresh_token_not_found');
}

/// Sem permissão na tabela (42501) ou 403. Com a sessão viva pode ser só
/// grant ou policy faltando, então só leva ao login se a sessão já sumiu.
bool partnerPermissionDenied(Object error) {
  if (error is PostgrestException) {
    return error.code == '42501' || error.code == '403';
  }
  if (error is FunctionException) return error.status == 403;
  return false;
}

/// A falha manda a tela de volta ao login?
///
/// [hasSession] é `auth.currentSession != null` no momento do erro.
bool partnerSessionExpired(Object error, {required bool hasSession}) {
  if (partnerAuthFailure(error)) return true;
  return !hasSession && partnerPermissionDenied(error);
}

enum PartnerSection {
  balance,
  withdrawals,
  reservations,
  agenda,
  rooms,
  invoices,
  reviews,
  ranking,
  rewards,
  house,
  news,
  stats,
}

class PartnerFiscalController extends Notifier<VenueFiscalProfile> {
  @override
  VenueFiscalProfile build() => demoHouseFiscal;

  void save(VenueFiscalProfile profile) => state = profile;
}

final partnerFiscalProvider =
    NotifierProvider<PartnerFiscalController, VenueFiscalProfile>(
      PartnerFiscalController.new,
    );

class PartnerAcceptanceController extends Notifier<List<LegalAcceptance>> {
  @override
  List<LegalAcceptance> build() => const [];

  void record({required String userId, String? venueId, DateTime? at}) {
    final when = at ?? DateTime.now();
    state = [
      ...state,
      for (final code in partnerAcceptanceCodes)
        LegalAcceptance(
          userId: userId,
          venueId: venueId,
          audience: 'partner',
          documentCode: code,
          documentVersion: legalDocumentVersion,
          acceptedAt: when,
        ),
    ];
  }
}

final partnerAcceptanceProvider =
    NotifierProvider<PartnerAcceptanceController, List<LegalAcceptance>>(
      PartnerAcceptanceController.new,
    );

class PartnerSessionController extends Notifier<PartnerAccount?> {
  var _loadTicket = 0;

  @override
  PartnerAccount? build() {
    if (!scapeUsesLiveBackend) return null;
    final auth = ref.read(partnerAuthGatewayProvider);
    // O Auth entrega o histórico depois do listen, num turno seguinte.
    // signedOut antigo se ignora enquanto currentSession != null.
    final sub = auth.onAuthStateChange.listen(
      (authState) {
        if (authState.event != AuthChangeEvent.signedOut) return;
        if (auth.hasCurrentSession) return;
        _loadTicket += 1;
        final ticket = _loadTicket;
        Future<void>(() {
          if (!_current(ticket)) return;
          if (ref.read(partnerAuthGatewayProvider).hasCurrentSession) return;
          _publish(null);
        });
      },
      onError: (Object error, StackTrace stack) {
        if (auth.hasCurrentSession ||
            !partnerSessionExpired(error, hasSession: false)) {
          return;
        }
        Future<void>(() async {
          if (!ref.mounted) return;
          await reportarErroTratado(error, stack, aviso: true);
          if (!ref.mounted) return;
          if (ref.read(partnerAuthGatewayProvider).hasCurrentSession) return;
          await _endSession();
        });
      },
    );
    ref.onDispose(sub.cancel);

    final userId = auth.userId;
    if (userId == null) return null;
    Future<void>(() {
      _load();
    });
    definirUsuarioDoSentry(userId);
    return PartnerAccount(
      email: auth.email ?? '',
      houseId: '',
      houseName: '',
      userId: userId,
      venueStatus: 'loading',
    );
  }

  /// Nulo quando a casa entrou. A frase quando a conta recusou.
  Future<String?> signIn({
    required String email,
    required String password,
  }) async {
    if (scapeUsesLiveBackend) {
      try {
        await ref
            .read(partnerAuthGatewayProvider)
            .signInWithPassword(email: email.trim(), password: password);
      } on Object catch (error) {
        return authErrorMessage(error, fallback: PartnerMessages.badLoginLive);
      }
      final expired = await _load();
      return expired ? PartnerMessages.sessionExpired : null;
    }
    if (!kAllowSampleLogin) return PartnerMessages.badLoginLive;
    final account = matchPartnerLogin(email, password);
    if (account == null) return PartnerMessages.badLogin;
    _publish(account);
    return null;
  }

  void adopt(PartnerAccount account) {
    _loadTicket += 1;
    _publish(account);
  }

  /// Relê o login. Fica na unidade aberta, salvo [venueId] (por exemplo, a
  /// unidade que acabou de ser cadastrada).
  Future<void> reload({String? venueId}) async {
    if (!scapeUsesLiveBackend) return;
    final current = state?.houseId;
    final prefer =
        venueId ?? (current != null && current.isNotEmpty ? current : null);
    await _load(preferVenueId: prefer, pinVenueId: venueId);
  }

  /// Troca a unidade aberta no painel, sem sair do login.
  Future<void> openVenue(String venueId) async {
    final current = state;
    if (current == null || current.houseId == venueId) return;
    for (final venue in current.venues) {
      if (venue.id != venueId) continue;
      ref.read(partnerSectionProvider.notifier).select(PartnerSection.balance);
      _publish(current.openVenue(venue));
      try {
        await ref.read(partnerVenuePreferenceProvider)(current.userId, venueId);
      } on Object catch (error, stack) {
        // A casa já abriu. Falhar o aparelho não volta para a tela de erro.
        await reportarErroTratado(error, stack);
      }
      return;
    }
  }

  Future<void> signOut() => _endSession();

  /// Verdadeira quando a sessão estava morta e a tela volta ao login.
  Future<bool> _load({String? preferVenueId, String? pinVenueId}) async {
    // A sessão do Auth já sumiu: não consulta venues como anon (42501/401).
    if (!_authHasSession()) {
      _loadTicket += 1;
      _publish(null);
      return true;
    }
    final ticket = ++_loadTicket;
    try {
      final account = await ref.read(partnerAccountLoadProvider)(
        preferVenueId: preferVenueId,
      );
      // Resultado de um ticket antigo não mexe na tela.
      if (!_current(ticket)) return false;
      if (!_authHasSession()) {
        _publish(null);
        return true;
      }
      _publish(account);
      if (account != null &&
          pinVenueId != null &&
          account.houseId == pinVenueId) {
        await savePartnerVenuePreference(account.userId, pinVenueId);
      }
      return false;
    } on Object catch (error, stack) {
      // Resultado de um ticket antigo é ignorado: não derruba uma carga
      // mais nova que deu certo.
      if (!_current(ticket)) return false;
      // O signedOut do Auth pode ter chegado durante a carga. 42501/403 só
      // contam como sessão morta se a sessão do Auth já sumiu.
      if (partnerSessionExpired(error, hasSession: _authHasSession())) {
        await reportarErroTratado(error, stack, aviso: true);
        if (!ref.mounted || !_current(ticket)) return true;
        if (state != null || _authHasSession()) {
          await _endSession();
        }
        return true;
      }
      await _onLoadFailed(error, stack, ticket);
      return false;
    }
  }

  bool _authHasSession() =>
      ref.read(partnerAuthGatewayProvider).hasCurrentSession;

  Future<void> _onLoadFailed(Object error, StackTrace stack, int ticket) async {
    if (partnerSessionExpired(error, hasSession: _authHasSession())) {
      await reportarErroTratado(error, stack, aviso: true);
      if (!_current(ticket)) return;
      await _endSession();
      return;
    }
    await reportarErroTratado(error, stack);
    if (!_current(ticket)) return;
    // A casa já estava na tela. Um timeout não pode derrubá-la.
    if (_hasLoadedAccount(state)) {
      ref
          .read(partnerSessionNoticeProvider.notifier)
          .show(PartnerMessages.couldNotRefresh);
      return;
    }
    _publish(_failedAccount());
  }

  Future<void> _endSession() async {
    _loadTicket += 1;
    if (ref.mounted) _publish(null);
    try {
      if (scapeUsesLiveBackend) {
        await ref
            .read(partnerAuthGatewayProvider)
            .signOut(scope: SignOutScope.local);
      }
    } on Object {
      // O refresh morto recusa a revogação. A sessão local já saiu.
    }
  }

  bool _current(int ticket) => ref.mounted && ticket == _loadTicket;

  /// Conta que o painel já mostrou. O placeholder de carga e a tela de erro não.
  bool _hasLoadedAccount(PartnerAccount? account) {
    if (account == null) return false;
    final status = account.venueStatus;
    return status != 'loading' && status != partnerSessionFailed;
  }

  PartnerAccount _failedAccount() {
    final auth = ref.read(partnerAuthGatewayProvider);
    final current = state;
    return PartnerAccount(
      email: auth.email ?? current?.email ?? '',
      houseId: '',
      houseName: '',
      userId: auth.userId ?? current?.userId ?? '',
      venueStatus: partnerSessionFailed,
    );
  }

  void _publish(PartnerAccount? account) {
    state = account;
    if (!scapeUsesLiveBackend) return;
    final id = account?.userId ?? '';
    definirUsuarioDoSentry(id.isEmpty ? null : id);
  }
}

class PartnerPreferDesk extends Notifier<bool> {
  @override
  bool build() => false;

  void open() => state = true;

  void close() => state = false;
}

final partnerPreferDeskProvider = NotifierProvider<PartnerPreferDesk, bool>(
  PartnerPreferDesk.new,
);

final partnerSessionProvider =
    NotifierProvider<PartnerSessionController, PartnerAccount?>(
      PartnerSessionController.new,
    );

/// Aviso leve quando a casa aberta continua e a releitura falhou.
class PartnerSessionNotice {
  const PartnerSessionNotice({this.text = ''});

  final String text;
}

class PartnerSessionNoticeController extends Notifier<PartnerSessionNotice> {
  @override
  PartnerSessionNotice build() => const PartnerSessionNotice();

  void show(String text) => state = PartnerSessionNotice(text: text);
}

final partnerSessionNoticeProvider =
    NotifierProvider<PartnerSessionNoticeController, PartnerSessionNotice>(
      PartnerSessionNoticeController.new,
    );

class PartnerSectionController extends Notifier<PartnerSection> {
  @override
  PartnerSection build() => PartnerSection.balance;

  void select(PartnerSection section) => state = section;
}

final partnerSectionProvider =
    NotifierProvider<PartnerSectionController, PartnerSection>(
      PartnerSectionController.new,
    );

class PartnerRevision extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

final partnerRevisionProvider = NotifierProvider<PartnerRevision, int>(
  PartnerRevision.new,
);

/// Conta quantas vezes a pessoa puxou a tela para atualizar. Os painéis que
/// leem os próprios dados (código da casa, documentos, avaliações, ranking,
/// subcontas) escutam este número e leem de novo quando ele muda.
class PartnerPullGeneration extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

final partnerPullGenerationProvider =
    NotifierProvider<PartnerPullGeneration, int>(PartnerPullGeneration.new);

/// Puxar para atualizar no Parceiro: avisa os painéis com leitura própria e
/// relê o painel da casa (saldo, reservas, agenda, salas e notas), com as
/// fotos assinadas de novo. Se a leitura falhar, o erro sobe para o
/// [PullToRefresh] avisar, e a tela continua com os dados antigos.
Future<void> reloadPartnerDesk(WidgetRef ref) {
  ref.read(partnerPullGenerationProvider.notifier).bump();
  return reloadProviders(ref, [partnerDeskProvider.future]);
}

final partnerRepositoryProvider = Provider<PartnerDesk>((ref) {
  if (kAllowSampleData) {
    if (!ref.watch(backendPlanProvider).connectsSupabase) {
      final groups = ref.watch(groupRepositoryProvider);
      final catalog = ref.watch(catalogRepositoryProvider);
      if (groups is! FakeGroupRepository || catalog is! FakeCatalogRepository) {
        throw StateError('O Parceiro desta versão usa o livro em memória.');
      }
      return PartnerRepository(
        groups: groups,
        catalog: catalog,
        database: ref.watch(fakeDatabaseProvider),
        clock: ref.watch(clockProvider),
      );
    }
  }
  return SupabasePartnerRepository(clock: ref.watch(clockProvider));
});

final partnerDeskProvider = FutureProvider<PartnerSnapshot?>((ref) async {
  final session = ref.watch(partnerSessionProvider);
  ref.watch(partnerRevisionProvider);
  if (session == null) {
    return null;
  }
  final fiscal = ref.watch(partnerFiscalProvider);
  try {
    return await ref
        .read(partnerRepositoryProvider)
        .load(session.houseId, fiscal: fiscal);
  } on Object catch (error, stack) {
    // Painel já aberto e a sessão sumiu no meio: volta ao login em vez da
    // tela "Não foi possível abrir" com Tentar de novo.
    final auth = ref.read(partnerAuthGatewayProvider);
    if (partnerSessionExpired(error, hasSession: auth.hasCurrentSession)) {
      await reportarErroTratado(error, stack, aviso: true);
      if (ref.mounted) {
        await ref.read(partnerSessionProvider.notifier).signOut();
      }
      return null;
    }
    rethrow;
  }
});
