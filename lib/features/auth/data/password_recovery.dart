import 'dart:async';

import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/features/auth/data/auth_messages.dart';
import 'package:scapematch/features/auth/data/password_strength.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// O que a volta do e-mail de senha pede para a tela fazer.
enum PasswordRecoveryPhase { none, choosePassword, expiredLink, otherDevice }

const resetSentLive = 'Se o e-mail tiver conta, o link já foi enviado.';

const resetSentExample = 'Neste exemplo o link não é enviado.';

const resetAskBody =
    'Enviamos um link se este e-mail tiver conta. Abra o e-mail neste mesmo navegador.';

const recoveryChooseTitle = 'Escolher senha nova';

const recoveryChooseBody = passwordRuleMessage;

const recoveryLeakNote = 'Senhas que já vazaram não entram.';

const passwordMismatchMessage = 'As senhas não são iguais.';

const passwordRecoverySavedMessage =
    'Senha atualizada. Você continua na conta.';

const recoveryExpiredTitle = 'Esse link não vale mais';

const recoveryExpiredBody =
    'O link de senha nova venceu ou já foi usado. Peça outro e abra o e-mail neste navegador.';

const recoveryOtherDeviceTitle = 'Abra no mesmo aparelho';

const recoveryOtherDeviceBody =
    'O link de senha nova só conclui no navegador em que você pediu. Abra o e-mail nesse aparelho, ou peça outro link por aqui.';

const recoverySessionMissingMessage =
    'O link não abriu a sessão. Peça outro neste navegador.';

PasswordRecoveryPhase recoveryPhaseFromEvent(AuthChangeEvent event) {
  if (event == AuthChangeEvent.passwordRecovery) {
    return PasswordRecoveryPhase.choosePassword;
  }
  return PasswordRecoveryPhase.none;
}

/// Erro do troca-código. O verifier fica no navegador que pediu o e-mail.
PasswordRecoveryPhase recoveryPhaseFromError(Object error) {
  final auth = error is AuthException ? error : null;
  final code = (auth?.code ?? '').toLowerCase();
  final text = (auth?.message ?? error.toString()).toLowerCase();
  if (text.contains('code verifier')) {
    return PasswordRecoveryPhase.otherDevice;
  }
  if (code == 'otp_expired' ||
      code == 'flow_state_expired' ||
      code == 'flow_state_not_found' ||
      text.contains('otp_expired') ||
      text.contains('email link is invalid') ||
      text.contains('link is invalid') ||
      text.contains('link has expired') ||
      (text.contains('expired') && text.contains('link'))) {
    return PasswordRecoveryPhase.expiredLink;
  }
  return PasswordRecoveryPhase.none;
}

/// Aviso do login quando o link vencido não é o de senha nova.
const expiredEmailLinkMessage = 'Esse link não vale mais.';

/// Falha que o Supabase deixa na URL quando o link não abre sessão.
///
/// `otp_expired` também volta do e-mail de cadastro. Sem `type=recovery`
/// (ou uma descrição que fale de recuperação) a tela de senha nova não abre.
PasswordRecoveryPhase recoveryPhaseFromUri(Uri uri) {
  final params = _authRedirectParams(uri);
  if (!_authRedirectMarksRecovery(params)) {
    return PasswordRecoveryPhase.none;
  }
  final code = (params['error_code'] ?? '').toLowerCase();
  final description = params['error_description'] ?? '';
  final error = params['error'] ?? '';
  if (error.isEmpty && code.isEmpty && description.isEmpty) {
    return PasswordRecoveryPhase.none;
  }
  final phase = recoveryPhaseFromError(
    AuthException(
      description.isEmpty ? '$error $code' : description,
      code: code.isEmpty ? null : code,
    ),
  );
  if (phase != PasswordRecoveryPhase.none) return phase;
  return PasswordRecoveryPhase.expiredLink;
}

/// Link de e-mail vencido que o login mostra fora da tela de senha nova.
String? expiredEmailLinkNotice(Uri uri) {
  if (recoveryPhaseFromUri(uri) != PasswordRecoveryPhase.none) return null;
  if (!_authRedirectLooksExpired(_authRedirectParams(uri))) return null;
  return expiredEmailLinkMessage;
}

Map<String, String> _authRedirectParams(Uri uri) {
  final params = <String, String>{...uri.queryParameters};
  if (uri.fragment.contains('=')) {
    params.addAll(Uri.splitQueryString(uri.fragment));
  }
  return params;
}

bool _authRedirectMarksRecovery(Map<String, String> params) {
  final type = (params['type'] ?? '').toLowerCase();
  final description = (params['error_description'] ?? '').toLowerCase();
  return type == 'recovery' || description.contains('recovery');
}

bool _authRedirectLooksExpired(Map<String, String> params) {
  final code = (params['error_code'] ?? '').toLowerCase();
  final description = (params['error_description'] ?? '').toLowerCase();
  return code == 'otp_expired' ||
      code == 'flow_state_expired' ||
      code == 'flow_state_not_found' ||
      description.contains('email link is invalid') ||
      description.contains('link is invalid') ||
      description.contains('link has expired') ||
      (description.contains('expired') && description.contains('link'));
}

PasswordRecoveryPhase _phase = PasswordRecoveryPhase.none;
var _listening = false;
final _phaseListeners = <void Function(PasswordRecoveryPhase)>[];

PasswordRecoveryPhase get currentPasswordRecoveryPhase => _phase;

/// A tela de teste usa isto no lugar do evento do Auth.
void presentPasswordRecovery(PasswordRecoveryPhase phase) {
  _publish(phase);
}

void clearPasswordRecovery() {
  _publish(PasswordRecoveryPhase.none);
}

void addPasswordRecoveryListener(
  void Function(PasswordRecoveryPhase) listener,
) {
  _phaseListeners.add(listener);
}

void removePasswordRecoveryListener(
  void Function(PasswordRecoveryPhase) listener,
) {
  _phaseListeners.remove(listener);
}

void _publish(PasswordRecoveryPhase phase) {
  if (_phase == phase) return;
  _phase = phase;
  for (final listener in List<void Function(PasswordRecoveryPhase)>.of(
    _phaseListeners,
  )) {
    listener(phase);
  }
}

/// Ouve o que o `Supabase.initialize` já emitiu. O stream repete o evento
/// de recuperação; um turno do loop deixa essa repetição chegar antes da UI.
Future<void> captureStartupPasswordRecovery() async {
  if (!scapeSupabaseReady || _listening) return;
  _listening = true;
  scapeSupabase.auth.onAuthStateChange.listen(
    (state) {
      final phase = recoveryPhaseFromEvent(state.event);
      if (phase != PasswordRecoveryPhase.none) _publish(phase);
    },
    onError: (Object error, StackTrace _) {
      final fromUri = recoveryPhaseFromUri(Uri.base);
      if (fromUri != PasswordRecoveryPhase.none) {
        _publish(fromUri);
        return;
      }
      final phase = recoveryPhaseFromError(error);
      // O mesmo texto de link vencido sai no cadastro. Sem marcador de
      // recuperação, o login mostra o aviso comum.
      if (phase == PasswordRecoveryPhase.expiredLink) return;
      if (phase != PasswordRecoveryPhase.none) _publish(phase);
    },
  );
  await Future<void>.delayed(Duration.zero);
  final fromUri = recoveryPhaseFromUri(Uri.base);
  if (fromUri != PasswordRecoveryPhase.none &&
      _phase == PasswordRecoveryPhase.none) {
    _publish(fromUri);
  }
}

/// Grava a senha da sessão aberta pelo link. Nulo quando a senha valeu.
Future<String?> saveRecoveredPassword(String password) async {
  final rejected = await rejectPassword(password);
  if (rejected != null) return rejected;
  if (!scapeSupabaseReady) return null;
  if (scapeSupabase.auth.currentUser == null) {
    return recoverySessionMissingMessage;
  }
  try {
    await scapeSupabase.auth.updateUser(UserAttributes(password: password));
    return null;
  } on Object catch (error) {
    return authErrorMessage(
      error,
      fallback: 'Não foi possível salvar a senha. Tente de novo.',
    );
  }
}
