import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Tentativas no carregamento inicial. A primeira conta; não há loop.
const transientRetryAttempts = 3;

/// Esperas curtas entre as tentativas. O tamanho é [transientRetryAttempts] - 1.
const transientRetryWaits = <Duration>[
  Duration(milliseconds: 200),
  Duration(milliseconds: 500),
];

/// Timeout, queda de rede e HTTP 5xx. 4xx e regra de negócio ficam de fora.
bool isTransientLoadError(Object error) {
  if (error is TimeoutException) {
    return true;
  }
  if (error is PostgrestException) {
    final code = int.tryParse(error.code ?? '');
    if (code != null && code >= 500 && code <= 599) {
      return true;
    }
    final text = '${error.message} ${error.details ?? ''}'.toLowerCase();
    return text.contains('timeout') ||
        text.contains('gateway') ||
        text.contains('unavailable');
  }
  final text = error.toString().toLowerCase();
  return text.contains('timeout') ||
      text.contains('socket') ||
      text.contains('failed host lookup') ||
      text.contains('connection');
}

/// Repete [load] só em falha transitória, com backoff curto e teto fixo.
Future<T> retryTransientLoad<T>(
  Future<T> Function() load, {
  Future<void> Function(Duration duration)? delay,
  void Function(Object error, int attempt)? onTransientFailure,
}) async {
  final wait = delay ?? Future<void>.delayed;
  for (var attempt = 0; attempt < transientRetryAttempts; attempt++) {
    try {
      return await load();
    } catch (error) {
      final last = attempt == transientRetryAttempts - 1;
      if (last || !isTransientLoadError(error)) {
        rethrow;
      }
      onTransientFailure?.call(error, attempt);
      await wait(transientRetryWaits[attempt]);
    }
  }
  throw StateError('retryTransientLoad esgotou sem resultado');
}
