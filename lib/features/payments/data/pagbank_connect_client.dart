import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/features/payments/data/pagbank_connect_return.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A casa já tem outra conta PagBank no servidor (409). A conta é da casa,
/// não do aparelho: só se troca desconectando a atual.
class PagbankConnectConflict implements Exception {
  const PagbankConnectConflict([this.message]);

  /// Texto do servidor (conta já tem outra, conta de outra casa...). Sem ele,
  /// vale a mensagem padrão.
  final String? message;
}

const pagbankConnectConflictMessage =
    'Esta casa já tem uma conta PagBank conectada. Para trocar, desconecte a atual na tela de saques e conecte de novo.';

/// Por que o retorno do PagBank Connect não ligou a casa. A mensagem genérica
/// ("Peça um link novo") fazia parecer que o link da PagBank tinha expirado.
enum PagbankConnectRefusal {
  /// 401: o Parceiro está deslogado nesta aba. A função para antes de ler o
  /// state e antes de trocar o code na PagBank.
  signedOut,

  /// 403 com error mfa/mfa_enroll: falta o autenticador (sessão aal2).
  mfa,
}

class PagbankConnectRefused implements Exception {
  const PagbankConnectRefused(this.reason);

  final PagbankConnectRefusal reason;
}

const pagbankConnectSignedOutMessage =
    'O Parceiro está deslogado nesta aba, por isso a casa não foi ligada. '
    'Entre no Parceiro e use o botão de conectar a PagBank dentro dele.';

const pagbankConnectMfaMessage =
    'Falta confirmar o autenticador do Parceiro, por isso a casa não foi '
    'ligada. Entre no Parceiro, confirme o código do autenticador e conecte a '
    'PagBank de novo pelo botão dentro dele.';

/// Troca `code` e `state` na função `pagbank-connect`. O servidor decide;
/// nada fica no aparelho.
Future<bool> completePagbankConnectCall(PagbankConnectReturn hit) async {
  try {
    final response = await scapeSupabase.functions.invoke(
      'pagbank-connect',
      body: {'code': hit.code, 'state': hit.state},
    );
    final data = response.data;
    return data is Map && data['linked'] == true;
  } on FunctionException catch (error) {
    if (error.status == 409) {
      final details = error.details;
      final text = details is Map ? details['message'] : null;
      throw PagbankConnectConflict(
        text is String && text.trim().isNotEmpty ? text.trim() : null,
      );
    }
    if (error.status == 401) {
      throw const PagbankConnectRefused(PagbankConnectRefusal.signedOut);
    }
    if (error.status == 403) {
      final details = error.details;
      final code = details is Map ? details['error'] : null;
      if (code == 'mfa' || code == 'mfa_enroll') {
        throw const PagbankConnectRefused(PagbankConnectRefusal.mfa);
      }
    }
    rethrow;
  }
}
