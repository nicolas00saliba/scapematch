import 'package:scapematch/features/auth/data/password_strength.dart';
import 'package:scapematch/features/legal/legal_documents.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// O Auth às vezes diz que o e-mail não existe. O pedido de senha nova
/// responde igual nos dois casos.
bool authResetLooksAbsent(Object error) {
  final raw = switch (error) {
    AuthException(:final message) => message,
    _ => error.toString(),
  };
  final text = raw.toLowerCase();
  return text.contains('user not found') ||
      text.contains('email not found') ||
      text.contains('email address not found');
}

/// Traduz o erro do Supabase Auth para a frase que a tela mostra.
String authErrorMessage(Object error, {required String fallback}) {
  final auth = error is AuthException ? error : null;
  final raw = auth?.message ?? error.toString();
  final code = (auth?.code ?? '').toLowerCase();
  final text = raw.toLowerCase();
  if (code == 'email_not_confirmed' || text.contains('email not confirmed')) {
    return 'Confirme o e-mail desta conta antes de entrar.';
  }
  if (code == 'insufficient_aal' || text.contains('insufficient_aal')) {
    return 'Confirme o autenticador da conta e tente de novo.';
  }
  if (text.contains('invalid login') ||
      text.contains('invalid credentials') ||
      text.contains('invalid email or password')) {
    return 'E-mail ou senha não conferem.';
  }
  if (text.contains('already registered') ||
      text.contains('already been registered') ||
      text.contains('user already')) {
    return 'Esse e-mail já tem conta. Entre com ele.';
  }
  if (text.contains('pwned') ||
      text.contains('leaked') ||
      text.contains('known to be weak')) {
    return leakedPasswordMessage;
  }
  if (text.contains('password') &&
      (text.contains('short') ||
          text.contains('least') ||
          text.contains('weak') ||
          text.contains('character'))) {
    return passwordRuleMessage;
  }
  if (text.contains('invalid') && text.contains('email')) {
    return 'Esse e-mail não é válido.';
  }
  if (text.contains('rate limit') || text.contains('too many')) {
    return 'Muitas tentativas. Espere um pouco e tente de novo.';
  }
  if (text.contains('network') || text.contains('socket')) {
    return 'Sem conexão. Tente de novo.';
  }
  if (text.contains('nascimento ja definido')) {
    return 'A data de nascimento já foi definida e não pode ser alterada.';
  }
  if (text.contains('menor de 13') || text.contains('menor de 18')) {
    return LegalDocuments.underMinimumAge;
  }
  if (text.contains('responsavel_required')) {
    return LegalDocuments.guardianRequired;
  }
  if (text.contains('birth_date_required')) {
    return 'Informe a data de nascimento para continuar.';
  }
  return fallback;
}
