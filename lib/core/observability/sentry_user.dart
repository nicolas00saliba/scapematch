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
///
/// [aviso] marca o evento como warning. O usuário do evento fica só com o
/// id, sem e-mail nem nome.
Future<void> reportarErroTratado(
  Object error,
  StackTrace stack, {
  bool aviso = false,
}) async {
  if (!Sentry.isEnabled) return;
  try {
    await Sentry.captureException(
      ThrowableMechanism(Mechanism(type: 'generic', handled: true), error),
      stackTrace: stack,
      withScope: (scope) async {
        if (aviso) scope.level = SentryLevel.warning;
        final id = scope.user?.id;
        await scope.setUser(
          id == null || id.isEmpty ? null : SentryUser(id: id),
        );
      },
    );
  } on Object {
    // O monitoramento não pode derrubar a tela.
  }
}
