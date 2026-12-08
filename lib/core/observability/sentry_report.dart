import 'package:sentry_flutter/sentry_flutter.dart';

/// Erro que a tela já mostrou. A captura manual fica tratada
/// (`handled: true`), ao contrário do erro automático do Flutter.
Future<void> reportarErroTratado(Object error, StackTrace stackTrace) {
  return Sentry.captureException(
    ThrowableMechanism(Mechanism(type: 'generic', handled: true), error),
    stackTrace: stackTrace,
  );
}
