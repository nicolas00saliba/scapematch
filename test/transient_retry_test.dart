import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/network/transient_retry.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('repete 504 com backoff curto e devolve o sucesso', () async {
    var calls = 0;
    final waits = <Duration>[];
    final value = await retryTransientLoad<int>(
      () async {
        calls += 1;
        if (calls < 3) {
          throw const PostgrestException(
            message: '',
            code: '504',
            details: 'Gateway Timeout',
          );
        }
        return 7;
      },
      delay: (duration) async {
        waits.add(duration);
      },
    );
    expect(value, 7);
    expect(calls, 3);
    expect(waits, isNotEmpty);
    expect(waits.length, lessThan(3));
  });

  test('não entra em loop: 5xx persistente para no limite', () async {
    var calls = 0;
    await expectLater(
      retryTransientLoad<int>(
        () async {
          calls += 1;
          throw const PostgrestException(
            message: '',
            code: '503',
            details: 'Unavailable',
          );
        },
        delay: (_) async {},
      ),
      throwsA(isA<PostgrestException>()),
    );
    expect(calls, 3);
  });

  test('erro 4xx não é repetido', () async {
    var calls = 0;
    await expectLater(
      retryTransientLoad<int>(() async {
        calls += 1;
        throw const PostgrestException(
          message: 'nope',
          code: '42501',
          details: 'permission denied',
        );
      }, delay: (_) async {}),
      throwsA(isA<PostgrestException>()),
    );
    expect(calls, 1);
  });
}
