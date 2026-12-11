import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/formatting/money_format.dart';
import 'package:scapematch/features/auth/presentation/auth_controller.dart';
import 'package:scapematch/features/groups/presentation/group_detail_view_model.dart';
import 'package:scapematch/features/groups/presentation/payment_confirmed_view.dart';
import 'package:scapematch/features/payments/data/payment_confirmation_ledger.dart';
import 'package:scapematch/providers/repositories.dart';

/// Status só das cobranças acompanhadas. Não lê o histórico inteiro.
final paymentChargeStatusProvider =
    Provider<Future<Map<String, String>> Function(Set<String> ids)>((ref) {
      final payments = ref.watch(playerPaymentsRepositoryProvider);
      return payments.statusesOf;
    });

/// Abre o aviso de pagamento quando a cobrança fica paga fora da folha.
///
/// A folha do Pix e a do cartão cobrem a cobrança enquanto estão abertas e
/// marcam como vista se o aviso aparecer ali. Com a folha fechada, este
/// ouvinte confere só em primeiro plano, com intervalo crescente, e para
/// quando não há cobrança na fila.
class PaymentConfirmationListener extends ConsumerStatefulWidget {
  const PaymentConfirmationListener({
    super.key,
    required this.child,
    this.navigatorKey,
    this.backoff = paymentConfirmationBackoff,
  });

  final Widget child;
  final GlobalKey<NavigatorState>? navigatorKey;
  final List<Duration> backoff;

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
  var _foreground = true;
  var _step = 0;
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
    final foreground = state == AppLifecycleState.resumed;
    if (foreground == _foreground) return;
    _foreground = foreground;
    _timer?.cancel();
    _timer = null;
    if (!foreground) return;
    _step = 0;
    unawaited(_checkThenSchedule());
  }

  void _onLedger() {
    _timer?.cancel();
    _timer = null;
    if (_ledger?.uncovered.isEmpty ?? true) {
      _step = 0;
      return;
    }
    _step = 0;
    unawaited(_checkThenSchedule());
  }

  Future<void> _boot() async {
    final userId = ref.read(authSessionProvider)?.id ?? '';
    _boundUser = userId;
    await _ledger?.bindUser(userId);
    if (!mounted) return;
    await _checkThenSchedule();
  }

  Future<void> _checkThenSchedule() async {
    await _check();
    if (!mounted || !_foreground || _showing) return;
    if (_ledger?.uncovered.isEmpty ?? true) {
      _step = 0;
      return;
    }
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = null;
    final steps = widget.backoff;
    if (steps.isEmpty || !_foreground || _showing) return;
    if (_ledger?.uncovered.isEmpty ?? true) return;
    final index = _step.clamp(0, steps.length - 1);
    final delay = steps[index];
    if (_step < steps.length - 1) _step++;
    _timer = Timer(delay, () {
      _timer = null;
      unawaited(_checkThenSchedule());
    });
  }

  Future<void> _check() async {
    final ledger = _ledger;
    if (ledger == null || !mounted || !_foreground) return;
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    try {
      do {
        _again = false;
        await ledger.load();
        if (!mounted || !_foreground) return;
        final now = DateTime.now();
        final waiting = List<AwaitingPayment>.of(ledger.uncovered);
        final fresh = <AwaitingPayment>[];
        for (final notice in waiting) {
          if (chargeWatchExpired(
            authorized: notice.authorized,
            trackedAt: notice.trackedAt,
            now: now,
          )) {
            ledger.drop(notice.chargeId);
          } else {
            fresh.add(notice);
          }
        }
        if (fresh.isEmpty || !mounted || !_foreground) return;
        final statuses = await _statusesOf({
          for (final notice in fresh) notice.chargeId,
        });
        if (!mounted || !_foreground) return;
        for (final notice in fresh) {
          if (!mounted || _showing) return;
          if (ledger.isCovered(notice.chargeId)) continue;
          final status = statuses[notice.chargeId];
          if (status == null) {
            ledger.noteMiss(notice.chargeId);
          } else {
            ledger.clearMiss(notice.chargeId);
          }
          final action = paymentWatchAction(
            status: status,
            misses: ledger.misses(notice.chargeId),
            authorized: notice.authorized,
            trackedAt: notice.trackedAt,
            now: now,
          );
          if (action == PaymentWatchAction.drop) {
            ledger.drop(notice.chargeId);
            continue;
          }
          if (action != PaymentWatchAction.show) continue;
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
      } while (_again && mounted && !_showing && _foreground);
    } finally {
      _busy = false;
    }
  }

  Future<Map<String, String>> _statusesOf(Set<String> ids) async {
    if (ids.isEmpty) return const {};
    try {
      return await ref.read(paymentChargeStatusProvider)(ids);
    } on Object {
      return const {};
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
      _timer?.cancel();
      _timer = null;
      _step = 0;
      unawaited(() async {
        await _ledger?.bindUser(userId);
        if (mounted) await _checkThenSchedule();
      }());
    });
    return widget.child;
  }
}
