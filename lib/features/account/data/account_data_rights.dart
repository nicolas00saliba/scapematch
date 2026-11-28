import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A conta não pode ser excluída agora. [blockers] traz os motivos que o
/// servidor devolveu (`owns_venue`, `upcoming_session`, `open_payment`,
/// `pending_refund`).
class AccountDeletionBlocked implements Exception {
  const AccountDeletionBlocked(this.blockers);

  final List<String> blockers;
}

/// Não foi possível concluir. O pedido pode ser repetido.
class AccountDataUnavailable implements Exception {
  const AccountDataUnavailable();
}

/// Direitos do titular da conta real: exportar os dados e excluir a conta.
abstract class AccountDataRights {
  /// Os dados da conta em JSON legível.
  Future<String> exportJson();

  /// Anonimiza a conta e tira o login. Lança [AccountDeletionBlocked].
  Future<void> deleteAccount();
}

class SupabaseAccountDataRights implements AccountDataRights {
  @override
  Future<String> exportJson() async {
    try {
      final data = await scapeSupabase.rpc('export_my_data');
      return const JsonEncoder.withIndent('  ').convert(data);
    } on Object {
      throw const AccountDataUnavailable();
    }
  }

  @override
  Future<void> deleteAccount() async {
    try {
      await scapeSupabase.functions.invoke(
        'delete-account',
        body: {'confirm': 'EXCLUIR'},
      );
    } on FunctionException catch (error) {
      final details = error.details;
      if (error.status == 409 && details is Map) {
        final raw = details['blockers'];
        if (raw is List) {
          throw AccountDeletionBlocked([for (final item in raw) '$item']);
        }
      }
      throw const AccountDataUnavailable();
    } on Object {
      throw const AccountDataUnavailable();
    }
  }
}

final accountDataRightsProvider = Provider<AccountDataRights>(
  (ref) => SupabaseAccountDataRights(),
);

/// Texto do motivo que impede a exclusão.
String accountBlockerLabel(String code) {
  return switch (code) {
    'owns_venue' => 'Você é dono de uma casa ativa. Peça a desativação da casa ao suporte antes.',
    'upcoming_session' =>
      'Você tem sessão marcada. Cancele ou jogue antes de excluir.',
    'open_payment' => 'Há um pagamento em andamento. Espere ele terminar.',
    'pending_refund' => 'Há um reembolso a caminho. Espere ele cair.',
    _ => 'Há uma pendência na conta.',
  };
}
