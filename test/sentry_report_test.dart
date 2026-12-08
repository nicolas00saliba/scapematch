import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/observability/sentry_report.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

void main() {
  test('erro tratado chega ao Sentry com mechanism.handled', () async {
    SentryEvent? captured;
    await Sentry.init((options) {
      options.dsn = 'https://publico@ingest.exemplo.invalid/1';
      options.sampleRate = 1;
      options.beforeSend = (event, hint) {
        captured = event;
        return null;
      };
    });
    addTearDown(Sentry.close);

    final error = StateError('22003');
    await reportarErroTratado(error, StackTrace.current);

    expect(captured, isNotNull);
    final exception = captured!.exceptions!.single;
    expect(exception.mechanism?.handled, isTrue);
    expect(exception.value, contains('22003'));
  });
}
