import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/features/auth/data/auth_messages.dart';
import 'package:scapematch/features/auth/data/auth_redirect.dart';

/// Pede o e-mail de senha nova da casa. Nulo quando o pedido foi aceito,
/// exista a conta ou não.
Future<String?> requestPartnerPasswordReset(String email) async {
  final trimmed = email.trim();
  if (!trimmed.contains('@')) return 'Informe um e-mail válido.';
  if (!scapeSupabaseReady) return null;
  try {
    await scapeSupabase.auth.resetPasswordForEmail(
      trimmed,
      redirectTo: webAuthRedirect(),
    );
    return null;
  } on Object catch (error) {
    if (authResetLooksAbsent(error)) return null;
    return authErrorMessage(
      error,
      fallback: 'Não foi possível enviar o e-mail. Tente de novo.',
    );
  }
}
