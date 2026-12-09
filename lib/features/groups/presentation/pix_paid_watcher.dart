import 'dart:async';

/// Confere de tempos em tempos se o Pix da parte já caiu. Só lê.
///
/// A pergunta [isPaid] é uma leitura do grupo (nada de cobrança). Uma leitura
/// só roda por vez, erro de rede é ignorado e a próxima tentativa continua.
/// Depois de [maxDuration] (contado em conferências, não no relógio) ela para. [onPaid] roda uma vez.
class PixPaidWatcher {
  PixPaidWatcher({
    required this.isPaid,
    required this.onPaid,
    this.interval = const Duration(seconds: 4),
    this.maxDuration = const Duration(minutes: 30),
  });

  final Future<bool> Function() isPaid;
  final void Function() onPaid;
  final Duration interval;
  final Duration maxDuration;

  Timer? _timer;
  var _ticks = 0;
  var _reading = false;
  var _stopped = false;
  var _fired = false;

  int get _maxTicks =>
      (maxDuration.inMicroseconds / interval.inMicroseconds).ceil();

  bool get running => _timer != null && !_stopped;

  void start() {
    if (_stopped || _timer != null) return;
    _timer = Timer.periodic(interval, (_) => check());
  }

  /// Uma conferência agora, por exemplo quando o app volta ao primeiro plano.
  Future<void> check() async {
    if (_stopped || _reading || _fired) return;
    if (_ticks >= _maxTicks) {
      stop();
      return;
    }
    _ticks++;
    _reading = true;
    try {
      final paid = await isPaid();
      if (paid && !_stopped && !_fired) {
        _fired = true;
        stop();
        onPaid();
      }
    } on Object {
      // Falha de leitura não é pagamento nem recusa. Tenta de novo.
    } finally {
      _reading = false;
    }
  }

  void stop() {
    _stopped = true;
    _timer?.cancel();
    _timer = null;
  }
}
