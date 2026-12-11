import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/formatting/money_format.dart';
import 'package:scapematch/features/auth/presentation/auth_controller.dart';
import 'package:scapematch/features/groups/presentation/group_detail_view_model.dart';
import 'package:scapematch/features/groups/presentation/payment_confirmed_view.dart';
import 'package:scapematch/features/payments/data/payment_confirmation_ledger.dart';
import 'package:scapematch/features/payments/data/player_payments_repository.dart';
import 'package:scapematch/providers/repositories.dart';

/// Status da cobrança na conta logada. Nulo quando a leitura falha ou a
/// cobrança ainda não aparece. `my_payments` já devolve a vaga do convidado
/// paga por quem convidou, porque o `user_id` é de quem pagou.
final paymentChargeStatusProvider =
    Provider<Future<String?> Function(String chargeId)>((ref) {
      final payments = ref.watch(playerPaymentsRepositoryProvider);
      return (chargeId) => readChargeStatus(payments, chargeId);
    });

Future<String?> readChargeStatus(
  PlayerPaymentsRepository payments,
  String chargeId,
) async {
  try {
    final rows = await payments.list();
    for (final row in rows) {
      if (row.id != chargeId) continue;
      if (row.refunded) return 'refunded';
      return row.status;
    }
  } on Object {
    return null;
  }
  return null;
}

const _terminalChargeStatus = {'failed', 'cancelled', 'refunded'};

/// Abre o aviso de pagamento quando a cobrança fica paga fora da folha.
///
/// A folha do Pix e a do cartão cobrem a cobrança enquanto estão abertas e
/// marcam como vista se o aviso aparecer ali. Com a folha fechada, este
/// ouvinte confere de tempos em tempos e também na próxima abertura.
class PaymentConfirmationListener extends ConsumerStatefulWidget {
  const PaymentConfirmationListener({
    super.key,
    required this.child,
    this.navigatorKey,
    this.interval = const Duration(seconds: 4),
  });

  final Widget child;
  final GlobalKey<NavigatorState>? navigatorKey;
  final Duration interval;

  @override
  ConsumerState<PaymentConfirmationListener> createState() =>
      _PaymentConfirmationListenerState();
}

class _PaymentConfirmationListenerState
    extends ConsumerState<PaymentConfirmationListener>
    with WidgetsBindingObserver {
  PaymentConfirmationLedger? _ledger;
  Timer? _timer;
  var _busy = false;
  var _again = false;
  var _showing = false;
  String? _boundUser;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final ledger = ref.read(paymentConfirmationLedgerProvider);
    ledger.addListener(_onLedger);
    _ledger = ledger;
    Future<void>.microtask(_boot);
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _ledger?.removeListener(_onLedger);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_check());
    }
  }

  void _onLedger() {
    if (_ledger?.uncovered.isEmpty ?? true) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _schedule();
    unawaited(_check());
  }

  Future<void> _boot() async {
    final userId = ref.read(authSessionProvider)?.id ?? '';
    _boundUser = userId;
    await _ledger?.bindUser(userId);
    if (!mounted) return;
    await _check();
    _schedule();
  }

  void _schedule() {
    if (_timer != null || _showing) return;
    if (_ledger?.uncovered.isEmpty ?? true) return;
    _timer = Timer(widget.interval, () {
      _timer = null;
      unawaited(_tick());
    });
  }

  Future<void> _tick() async {
    await _check();
    if (mounted) _schedule();
  }

  Future<void> _check() async {
    final ledger = _ledger;
    if (ledger == null || !mounted) return;
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    try {
      do {
        _again = false;
        await ledger.load();
        if (!mounted) return;
        final waiting = List<AwaitingPayment>.of(ledger.uncovered);
        for (final notice in waiting) {
          if (!mounted || _showing) return;
          final status = await _statusOf(notice.chargeId);
          if (!mounted || ledger.isCovered(notice.chargeId)) continue;
          if (status == null) continue;
          if (_terminalChargeStatus.contains(status)) {
            ledger.drop(notice.chargeId);
            continue;
          }
          if (status != 'paid') continue;
          final context = _sheetContext();
          if (context == null) {
            _again = true;
            return;
          }
          if (!ledger.claim(notice.chargeId)) continue;
          await _refreshSeat(notice);
          if (!context.mounted) return;
          _showing = true;
          _timer?.cancel();
          _timer = null;
          await showPaymentConfirmed(
            context,
            amountLabel: formatPrice(notice.amountCents),
            roomName: notice.roomName,
            houseName: notice.houseName,
            startsAt: notice.startsAt,
          );
          _showing = false;
          _again = true;
          break;
        }
      } while (_again && mounted && !_showing);
    } finally {
      _busy = false;
    }
  }

  Future<String?> _statusOf(String chargeId) async {
    try {
      return await ref.read(paymentChargeStatusProvider)(chargeId);
    } on Object {
      return null;
    }
  }

  BuildContext? _sheetContext() {
    final overlay = widget.navigatorKey?.currentState?.overlay;
    final context = overlay?.context;
    if (context == null || !context.mounted) return null;
    return context;
  }

  Future<void> _refreshSeat(AwaitingPayment notice) async {
    final groupId = notice.groupId;
    if (groupId.isEmpty) return;
    final model = groupDetailViewModelProvider(groupId);
    if (!ref.read(model.exists)) return;
    final notifier = ref.read(model.notifier);
    final guest = notice.guestMemberId;
    if (guest != null && guest.isNotEmpty) {
      await notifier.isGuestShareSettled(guest);
    } else {
      await notifier.isMyShareSettled();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authSessionProvider, (previous, next) {
      final userId = next?.id ?? '';
      if (userId == _boundUser) return;
      _boundUser = userId;
      unawaited(() async {
        await _ledger?.bindUser(userId);
        if (mounted) await _check();
      }());
    });
    return widget.child;
  }
}
