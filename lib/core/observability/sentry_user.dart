import 'package:sentry_flutter/sentry_flutter.dart';

/// Liga o erro ao login só pelo id. Sem e-mail, nome ou outro dado pessoal.
void definirUsuarioDoSentry(String? userId) {
  if (!Sentry.isEnabled) return;
  final id = userId?.trim() ?? '';
  final user = id.isEmpty ? null : SentryUser(id: id);
  Sentry.configureScope((scope) async {
    await scope.setUser(user);
  });
}

/// Manda o erro ao Sentry como tratado, para não virar fatal no zone.
Future<void> reportarErroTratado(Object error, StackTrace stack) async {
  if (!Sentry.isEnabled) return;
  try {
    await Sentry.captureException(
      ThrowableMechanism(Mechanism(type: 'generic', handled: true), error),
      stackTrace: stack,
    );
  } on Object {
    // O monitoramento não pode derrubar a tela.
  }
}
