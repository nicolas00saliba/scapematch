import 'dart:async';

import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:scapematch/core/formatting/money_format.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/motion.dart';
import 'package:scapematch/features/groups/domain/group_outcomes.dart';
import 'package:scapematch/features/legal/legal_documents.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';
import 'package:scapematch/features/groups/presentation/payment_confirmed_view.dart';
import 'package:scapematch/features/groups/presentation/pix_paid_watcher.dart';
import 'package:scapematch/features/payments/data/card_payment_flow.dart';
import 'package:scapematch/features/payments/data/payment_confirmation_ledger.dart';
import 'package:scapematch/features/payments/domain/card_installments.dart';
import 'package:scapematch/features/growth/domain/next_escape.dart';
import 'package:scapematch/features/payments/presentation/installment_summary.dart';
import 'package:scapematch/features/payments/presentation/seat_price_view.dart';
import 'package:scapematch/features/scape_points/domain/free_session_progress.dart';
import 'package:scapematch/features/scape_points/presentation/free_session_progress_bar.dart';
import 'package:scapematch/features/payments/domain/live_charge.dart';
import 'package:scapematch/features/payments/domain/payment_method.dart';
import 'package:scapematch/features/payments/presentation/card_entry_fields.dart';
import 'package:scapematch/features/payments/presentation/own_card_holder.dart';
import 'package:scapematch/providers/repositories.dart';
import 'package:scapematch/features/scape_points/domain/scape_wallet.dart';
import 'package:scapematch/features/scape_points/presentation/reward_rules_controller.dart';
import 'package:scapematch/features/wallet/presentation/wallet_providers.dart';

/// Cartão de exemplo. O pagamento simulado não envia número.
final payTestCard = PaymentMethod(
  id: 'card-test-visa',
  brand: CardBrand.visa,
  last4: '4242',
  nickname: 'Cartão de teste',
);

/// O que a folha faz com a resposta de `create-charge` ou da demonstração.
enum PaySheetOutcome { dismissed, reserved, paid }

/// Resultado que a folha desenha. O Pix real traz o copia-e-cola do PagBank.
class ShareChargeView {
  const ShareChargeView({
    this.outcome = PaySheetOutcome.dismissed,
    this.pixCode,
    this.pixImageBase64,
    this.message,
    this.chargeId,
  });

  final PaySheetOutcome outcome;
  final String? pixCode;
  final String? pixImageBase64;
  final String? message;

  /// Id da cobrança, para o aviso não repetir depois que a folha fecha.
  final String? chargeId;

  bool get hasError => message != null && message!.isNotEmpty;

  bool get confirms =>
      outcome == PaySheetOutcome.reserved || outcome == PaySheetOutcome.paid;

  factory ShareChargeView.fromResult(PayShareResult result) {
    return switch (result) {
      PayShareSuccess(:final charge) => ShareChargeView(
        outcome: _outcomeOf(charge),
        pixCode: charge != null && charge.hasPixCode && !charge.confirmsSeat
            ? charge.qrCode
            : null,
        pixImageBase64: charge != null && !charge.confirmsSeat
            ? charge.qrImageBase64
            : null,
        chargeId: charge != null && charge.chargeId.isNotEmpty
            ? charge.chargeId
            : null,
      ),
      PayShareFailure(:final message) => ShareChargeView(
        message: message ?? liveChargeFailed,
      ),
    };
  }
}

PaySheetOutcome _outcomeOf(LiveCharge? charge) {
  if (charge == null) return PaySheetOutcome.reserved;
  if (charge.settlesPaid) return PaySheetOutcome.paid;
  if (charge.confirmsSeat) return PaySheetOutcome.reserved;
  return PaySheetOutcome.dismissed;
}

/// Abre o pagamento da parte. No modo real a cobrança é a do PagBank.
/// Na demonstração o Pix e o botão continuam simulados.
Future<PaySheetOutcome> showPayShareSheet({
  required BuildContext context,
  required int amountCents,
  required String reference,
  required Future<ShareChargeView> Function(
    PaymentMethodKind kind, {
    String? savedCardId,
    int installments,
    int? expectedAmountCents,
  })
  onPay,
  Future<ShareChargeView> Function(
    CardDraft card, {
    int installments,
    int? expectedAmountCents,
  })?
  onPayNewCard,
  Future<List<CardInstallmentOption>> Function(int principalCents)?
  quoteInstallments,
  PointSpendChoice? points,
  Future<PointSpendChoice?> Function(int points)? requotePoints,
  int discountCents = 0,
  String coverAsset = '',
  String coverUrl = '',
  String houseName = '',
  String houseId = '',
  String roomName = '',
  DateTime? startsAt,
  Future<bool> Function()? isShareSettled,
  void Function(int chargedCents)? onPixIssued,
  void Function(String chargeId)? onChargeWatch,
  Duration pixCheckInterval = const Duration(seconds: 4),
  String title = 'Pagar minha parte',
  bool guardianPaymentNotice = false,
  String groupId = '',
  String? guestMemberId,
  int? availablePoints,
  bool pointsAreSample = false,
  FreeSessionQuote? freeSessionQuote,
  List<NextEscapeRoom> nextRooms = const [],
  VoidCallback? onInvite,
  void Function(String roomId)? onOpenRoom,
}) async {
  final outcome = await showModalBottomSheet<PaySheetOutcome>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    barrierColor: Colors.black.withValues(alpha: 0.48),
    backgroundColor: Theme.of(context).colorScheme.surface,
    builder: (context) {
      return PayShareSheet(
        amountCents: amountCents,
        reference: reference,
        onPay: onPay,
        onPayNewCard: onPayNewCard,
        quoteInstallments: quoteInstallments,
        points: points,
        requotePoints: requotePoints,
        discountCents: discountCents > 0
            ? discountCents
            : points?.discountCents ?? 0,
        coverAsset: coverAsset,
        coverUrl: coverUrl,
        houseName: houseName,
        houseId: houseId,
        roomName: roomName,
        startsAt: startsAt,
        isShareSettled: isShareSettled,
        onPixIssued: onPixIssued,
        onChargeWatch: onChargeWatch,
        pixCheckInterval: pixCheckInterval,
      title: title,
      guardianPaymentNotice: guardianPaymentNotice,
      groupId: groupId,
        guestMemberId: guestMemberId,
        availablePoints: availablePoints,
        pointsAreSample: pointsAreSample,
        freeSessionQuote: freeSessionQuote,
        nextRooms: nextRooms,
        onInvite: onInvite,
        onOpenRoom: onOpenRoom,
      );
    },
  );
  return outcome ?? PaySheetOutcome.dismissed;
}

class PayShareSheet extends ConsumerStatefulWidget {
  const PayShareSheet({
    super.key,
    required this.amountCents,
    required this.reference,
    required this.onPay,
    this.onPayNewCard,
    this.quoteInstallments,
    this.points,
    this.requotePoints,
    this.discountCents = 0,
    this.coverAsset = '',
    this.coverUrl = '',
    this.houseName = '',
    this.houseId = '',
    this.roomName = '',
    this.startsAt,
    this.isShareSettled,
    this.onPixIssued,
    this.onChargeWatch,
    this.pixCheckInterval = const Duration(seconds: 4),
    this.title = 'Pagar minha parte',
    this.guardianPaymentNotice = false,
    this.groupId = '',
    this.guestMemberId,
    this.availablePoints,
    this.pointsAreSample = false,
    this.freeSessionQuote,
    this.nextRooms = const [],
    this.onInvite,
    this.onOpenRoom,
  });

  final int amountCents;
  final String reference;
  final String coverAsset;
  final String coverUrl;
  final String houseName;
  final String houseId;
  final String roomName;
  final DateTime? startsAt;

  /// Leitura do grupo: verdadeiro quando a minha parte já está paga. Só existe
  /// no modo real. Enquanto o Pix espera, a folha pergunta de tempos em tempos.
  final Future<bool> Function()? isShareSettled;

  /// Avisa a tela do grupo que um Pix foi gerado, com o valor cobrado.
  final void Function(int chargedCents)? onPixIssued;

  /// Cobrança ainda não paga. A tela do grupo usa o id para não repetir
  /// o aviso se o ouvinte do app chegar primeiro.
  final void Function(String chargeId)? onChargeWatch;
  final Duration pixCheckInterval;
  final String groupId;
  final String? guestMemberId;
  final String title;
  final bool guardianPaymentNotice;
  final int? availablePoints;
  final bool pointsAreSample;
  final FreeSessionQuote? freeSessionQuote;
  final List<NextEscapeRoom> nextRooms;
  final VoidCallback? onInvite;
  final void Function(String roomId)? onOpenRoom;
  final PointSpendChoice? points;
  final Future<PointSpendChoice?> Function(int points)? requotePoints;
  final int discountCents;
  final Future<ShareChargeView> Function(
    PaymentMethodKind kind, {
    String? savedCardId,
    int installments,
    int? expectedAmountCents,
  })
  onPay;
  final Future<ShareChargeView> Function(
    CardDraft card, {
    int installments,
    int? expectedAmountCents,
  })?
  onPayNewCard;
  final Future<List<CardInstallmentOption>> Function(int principalCents)?
  quoteInstallments;

  @override
  ConsumerState<PayShareSheet> createState() => _PayShareSheetState();
}

class _PayShareSheetState extends ConsumerState<PayShareSheet> {
  PaymentMethodKind? _method;
  var _busy = false;
  PaySheetOutcome? _seat;
  var _copied = false;
  String? _error;
  String? _issuedPix;
  Uint8List? _issuedPixImage;
  String? _cardId = payTestCard.id;
  var _payMode = 'money';
  var _quoting = false;
  var _hybridPoints = 1;
  var _installments = 1;
  var _quoteToken = 0;
  List<CardInstallmentOption>? _remotePlans;
  final _entry = CardEntryControllers();
  PixPaidWatcher? _pixWatcher;
  var _pixPaid = false;
  String? _trackedId;
  var _announced = false;
  PaymentConfirmationLedger? _ledger;

  bool get _done => _seat != null;

  int get _chargedCents {
    final points = widget.points;
    if (points != null && points.use && points.points > 0) {
      final charged = points.chargedCents;
      return charged < 0 ? 0 : charged;
    }
    final cash = widget.amountCents - widget.discountCents;
    return cash < 0 ? 0 : cash;
  }

  int get _sliderMax {
    final points = widget.points;
    if (points == null) return 0;
    return points.maxPoints > 0 ? points.maxPoints : points.points;
  }

  Future<void> _setPayMode(String mode) async {
    final points = widget.points;
    if (points == null) return;
    if (mode == 'money') {
      setState(() {
        _payMode = mode;
        points.use = false;
        _installments = 1;
        _remotePlans = null;
      });
      return;
    }
    if (mode == 'points') {
      final requote = widget.requotePoints;
      PointSpendChoice? full;
      if (requote != null && _sliderMax > 0) {
        setState(() => _quoting = true);
        full = await requote(_sliderMax);
        if (!mounted) return;
      }
      setState(() {
        _quoting = false;
        _payMode = mode;
        if (full != null) points.applyQuote(_quoteMap(full));
        points.use = points.points > 0;
        _installments = 1;
        _remotePlans = null;
      });
      return;
    }
    final start = points.points > 0 && points.points < _sliderMax
        ? points.points
        : (_sliderMax > 1 ? _sliderMax ~/ 2 : _sliderMax);
    setState(() {
      _payMode = mode;
      _hybridPoints = start;
      points.use = true;
    });
    await _requoteHybrid(start);
  }

  Future<void> _requoteHybrid(int requested) async {
    final points = widget.points;
    final requote = widget.requotePoints;
    if (points == null) return;
    if (requote == null) {
      setState(() => points.use = requested > 0);
      return;
    }
    setState(() => _quoting = true);
    final next = await requote(requested);
    if (!mounted) return;
    setState(() {
      _quoting = false;
      if (next != null) points.applyQuote(_quoteMap(next));
      points.use = points.points > 0;
      _installments = 1;
      _remotePlans = null;
    });
    if (_method == PaymentMethodKind.card && _chargedCents > 0) {
      _loadQuote();
    }
  }

  Map<String, dynamic> _quoteMap(PointSpendChoice choice) {
    return {
      'points': choice.points,
      'subsidy_cents': choice.subsidyCents,
      'charged_cents': choice.chargedCents,
      'first_booking_discount_cents': choice.discountCents,
      'points_only': choice.pointsOnly,
      'max_points': choice.maxPoints,
    };
  }

  List<CardInstallmentOption> get _plans {
    final remote = _remotePlans;
    if (remote != null && remote.isNotEmpty) return remote;
    return cardInstallmentOptions(principalCents: _chargedCents);
  }

  Future<void> _openInstallments() async {
    final picked = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (context) => InstallmentPickerPage(
          options: _plans,
          selected: _chosenPlan().count,
        ),
      ),
    );
    if (!mounted || picked == null) return;
    setState(() => _installments = picked);
  }

  CardInstallmentOption _chosenPlan() {
    final plans = _plans;
    for (final plan in plans) {
      if (plan.count == _installments && plan.enabled) return plan;
    }
    return plans.first;
  }

  Future<void> _loadQuote() async {
    final cents = _chargedCents;
    final quote = widget.quoteInstallments;
    if (quote == null) {
      if (!mounted) return;
      setState(() => _remotePlans = null);
      return;
    }
    final token = ++_quoteToken;
    try {
      final plans = await quote(cents);
      if (!mounted || token != _quoteToken) return;
      setState(() {
        _remotePlans = plans;
        if (!_plans.any(
          (plan) => plan.count == _installments && plan.enabled,
        )) {
          _installments = 1;
        }
      });
    } catch (_) {
      if (!mounted || token != _quoteToken) return;
      setState(() => _remotePlans = null);
    }
  }

  void _rememberCharge(
    String? chargeId, {
    required bool paid,
    bool authorized = false,
  }) {
    final id = chargeId?.trim() ?? '';
    if (id.isEmpty) return;
    _trackedId = id;
    final ledger = ref.read(paymentConfirmationLedgerProvider);
    _ledger = ledger;
    unawaited(ledger.load());
    if (paid) {
      _announced = true;
      ledger.claim(id);
      return;
    }
    ledger.track(
      AwaitingPayment(
        chargeId: id,
        amountCents: _chargedCents,
        roomName: widget.roomName,
        houseName: widget.houseName,
        startsAt: widget.startsAt,
        groupId: widget.groupId,
        guestMemberId: widget.guestMemberId,
        authorized: authorized,
      ),
    );
    ledger.cover(id);
    widget.onChargeWatch?.call(id);
  }

  void _watchPix() {
    final check = widget.isShareSettled;
    if (check == null || _pixWatcher != null) return;
    final watcher = PixPaidWatcher(
      interval: widget.pixCheckInterval,
      isPaid: check,
      onPaid: () {
        if (!mounted || _done) return;
        _rememberCharge(_trackedId, paid: true);
        setState(() {
          _pixPaid = true;
          _seat = PaySheetOutcome.paid;
          _error = null;
        });
      },
    );
    _pixWatcher = watcher;
    watcher.start();
  }

  @override
  void dispose() {
    final id = _trackedId;
    final ledger = _ledger;
    _pixWatcher?.stop();
    _entry.dispose();
    if (id != null && !_announced && ledger != null) {
      ledger.uncover(id);
    }
    super.dispose();
  }

  /// Payload local da demonstração. O modo real não usa isto.
  String get _samplePixCode {
    final cents = widget.amountCents.toString().padLeft(4, '0');
    return '00020126580014BR.GOV.BCB.PIX0136scapematch.${widget.reference}'
        '.52040000530398654$cents';
  }

  Future<void> _copy(String code) async {
    try {
      await Clipboard.setData(ClipboardData(text: code));
    } catch (_) {
      // O teste do widget nem sempre entrega a área de transferência.
    }
    if (!mounted) {
      return;
    }
    setState(() => _copied = true);
  }

  String? _savedCardId(List<PaymentMethod> cards) {
    if (_cardId != null &&
        _cardId != payTestCard.id &&
        cards.any((card) => card.id == _cardId)) {
      return _cardId;
    }
    final saved = [
      for (final card in cards)
        if (card.id != payTestCard.id) card,
    ];
    if (saved.length == 1) return saved.single.id;
    return null;
  }

  String? _displayedCardId(List<PaymentMethod> cards, {required bool live}) {
    if (cards.any((card) => card.id == _cardId)) return _cardId;
    if (live && cards.length == 1) return cards.single.id;
    return _cardId;
  }

  Future<void> _toggleOwn(bool checked) async {
    setState(() => _entry.ownCard = checked);
    if (!checked) return;
    final ok = await fillOwnCardHolder(
      context: context,
      ref: ref,
      entry: _entry,
    );
    if (!mounted) return;
    setState(() {
      _entry.ownCard = ok;
      _error = ok ? null : 'Não foi possível usar os dados do perfil.';
    });
  }

  Future<void> _confirm() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final live = ref.read(backendPlanProvider).connectsSupabase;
    _entry.requireHolderDocument = live;
    final pointsOnly = _chargedCents == 0 && widget.points?.use == true;
    final method = _method;
    if (!pointsOnly && method == null) {
      if (!mounted) return;
      setState(() => _busy = false);
      return;
    }
    final draft =
        !pointsOnly && method == PaymentMethodKind.card && _entry.started
        ? _entry.draft
        : null;
    if (!pointsOnly &&
        method == PaymentMethodKind.card &&
        _entry.started &&
        draft == null) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = live && _entry.holderDocumentProblem != null
            ? _entry.holderDocumentProblem
            : 'Não foi possível pagar com este cartão.';
      });
      return;
    }

    final chosen = _chosenPlan();
    final ShareChargeView view;
    if (pointsOnly) {
      view = await widget.onPay(PaymentMethodKind.pix, expectedAmountCents: 0);
    } else if (draft != null) {
      final payNew = widget.onPayNewCard;
      view = payNew == null
          ? const ShareChargeView(message: liveChargeFailed)
          : await payNew(
              draft,
              installments: chosen.count,
              expectedAmountCents: chosen.totalCents,
            );
    } else if (live &&
        method == PaymentMethodKind.card &&
        _savedCardId(_savedCards()) == null) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = liveChooseCard;
      });
      return;
    } else {
      view = await widget.onPay(
        method!,
        savedCardId: method == PaymentMethodKind.card
            ? _savedCardId(_savedCards())
            : null,
        installments: method == PaymentMethodKind.card ? chosen.count : 1,
        expectedAmountCents: method == PaymentMethodKind.card
            ? chosen.totalCents
            : null,
      );
    }
    if (!mounted) return;
    if (!live) {
      final ok = view.confirms && !view.hasError;
      setState(() {
        _busy = false;
        _seat = ok ? PaySheetOutcome.reserved : null;
        _error = ok ? null : 'Não foi possível pagar com este cartão.';
      });
      return;
    }
    if (view.hasError) {
      setState(() {
        _busy = false;
        _error = view.message;
      });
      return;
    }
    final pix = view.pixCode?.trim();
    if (pix != null && pix.isNotEmpty) {
      setState(() {
        _busy = false;
        _issuedPix = pix;
        _issuedPixImage = decodePixQrImage(view.pixImageBase64);
        _copied = false;
        _error = null;
      });
      widget.onPixIssued?.call(_chargedCents);
      _rememberCharge(view.chargeId, paid: false);
      _watchPix();
      return;
    }
    if (view.confirms) {
      _pixWatcher?.stop();
      _rememberCharge(
        view.chargeId,
        paid: view.outcome == PaySheetOutcome.paid,
        authorized: view.outcome == PaySheetOutcome.reserved,
      );
      setState(() {
        _busy = false;
        _seat = view.outcome;
        _error = null;
      });
      return;
    }
    setState(() {
      _busy = false;
      _error = liveChargeFailed;
    });
  }

  List<PaymentMethod> _savedCards() {
    return ref.read(paymentMethodsProvider).asData?.value ?? const [];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final height = MediaQuery.sizeOf(context).height;
    final saved = ref.watch(paymentMethodsProvider).asData?.value ?? const [];
    final live = ref.watch(backendPlanProvider).connectsSupabase;
    final rules = ref.watch(rewardRulesProvider);
    final cards = live ? saved : [payTestCard, ...saved];
    _entry.requireHolderDocument = live;
    final issuedPix = _issuedPix;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: height * 0.92),
        child: AnimatedSwitcher(
          duration: scapeDuration(context, const Duration(milliseconds: 320)),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: _done
              ? PaymentConfirmedView(
                  key: AppKeys.payConfirmed,
                  paid: _pixPaid || _seat == PaySheetOutcome.paid,
                  viaCard:
                      _method == PaymentMethodKind.card && _chargedCents > 0,
                  amountLabel: formatPrice(_chargedCents),
                  roomName: widget.roomName,
                  houseName: widget.houseName,
                  startsAt: widget.startsAt,
                  simulatedNotice: live ? null : GroupMessages.simulatedNotice,
                  footnote: live && !(_pixPaid || _seat == PaySheetOutcome.paid)
                      ? GroupMessages.chargeOnlyIfCloses
                      : null,
                  onInvite: widget.onInvite,
                  availablePoints: widget.availablePoints,
                  pointsAreSample: widget.pointsAreSample,
                  freeSessionQuote: widget.freeSessionQuote,
                  cashbackLine: checkoutCashbackLine(rules),
                  nextRooms: widget.nextRooms,
                  onOpenRoom: widget.onOpenRoom,
                  onClose: () => Navigator.pop(
                    context,
                    !live ? PaySheetOutcome.reserved : _seat,
                  ),
                )
              : issuedPix != null
              ? _IssuedPix(
                  key: const Key('pay-pix-panel'),
                  code: issuedPix,
                  image: _issuedPixImage,
                  copied: _copied,
                  waiting: widget.isShareSettled != null,
                  onCopy: () => _copy(issuedPix),
                )
              : ListView(
                  key: AppKeys.paySheet,
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                  children: [
                    Text(
                      widget.title,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                    if (widget.guardianPaymentNotice) ...[
                      Text(
                        LegalDocuments.guardianPaymentNotice,
                        key: AppKeys.guardianPaymentNotice,
                      ),
                      const SizedBox(height: 8),
                    ],
                    const SizedBox(height: 8),
                    SeatPriceView(
                      priceCents: _chargedCents,
                      perPerson: false,
                    ),
                    if (widget.availablePoints != null &&
                        widget.freeSessionQuote != null) ...[
                      const SizedBox(height: 12),
                      FreeSessionGoalView(
                        points: widget.availablePoints!,
                        quote: widget.freeSessionQuote,
                      ),
                    ],
                    const SizedBox(height: 8),
                    Text(
                      checkoutCashbackLine(rules),
                      key: AppKeys.payCashbackRange,
                    ),
                    const SizedBox(height: 8),
                    if (widget.discountCents > 0) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Desconto de primeira reserva − ${formatPrice(widget.discountCents)}. A casa recebe o valor cheio.',
                        key: AppKeys.payFirstDiscount,
                      ),
                    ],
                    if (widget.points != null && _sliderMax <= 0)
                      const Text(
                        'Esta conta ainda não tem pontos para esta reserva.',
                      ),
                    if (widget.points != null && _sliderMax > 0) ...[
                      const SizedBox(height: 8),
                      SegmentedButton<String>(
                        key: AppKeys.payUsePoints,
                        segments: const [
                          ButtonSegment(
                            value: 'money',
                            label: Text('Dinheiro'),
                          ),
                          ButtonSegment(value: 'points', label: Text('Pontos')),
                          ButtonSegment(
                            value: 'hybrid',
                            label: Text('Híbrido'),
                          ),
                        ],
                        selected: {_payMode},
                        onSelectionChanged: _busy || _quoting
                            ? null
                            : (value) => _setPayMode(value.first),
                      ),
                      if (_payMode == 'hybrid' && _sliderMax > 1) ...[
                        const SizedBox(height: 8),
                        Slider(
                          key: AppKeys.payPointsSlider,
                          min: 1,
                          max: _sliderMax.toDouble(),
                          divisions: _sliderMax - 1,
                          value: _hybridPoints.clamp(1, _sliderMax).toDouble(),
                          label: formatPoints(_hybridPoints),
                          onChanged: _busy || _quoting
                              ? null
                              : (value) => setState(
                                  () => _hybridPoints = value.round(),
                                ),
                          onChangeEnd: _busy || _quoting
                              ? null
                              : (value) => _requoteHybrid(value.round()),
                        ),
                      ],
                      if (_payMode != 'money')
                        Text(
                          widget.points!.chargedCents == 0
                              ? 'Paga ${formatPoints(widget.points!.points)} pontos. Sem cobrança no PagBank. Se a reserva for cancelada, os pontos voltam.'
                              : 'Abate ${formatPrice(widget.points!.subsidyCents)} em pontos. O restante sai em dinheiro. A casa recebe o valor cheio.',
                        ),
                    ],
                    if (_chargedCents == 0 && widget.points?.use == true)
                      const Text(
                        'Sem cobrança no PagBank. A casa recebe o líquido pelo complemento da reserva de pontos.',
                      )
                    else ...[
                      const SizedBox(height: 4),
                      Text(
                        live
                            ? (_method == PaymentMethodKind.pix
                                  ? GroupMessages.livePixNotice
                                  : GroupMessages.chargeOnlyIfCloses)
                            : GroupMessages.simulatedNotice,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: _MethodTile(
                              key: AppKeys.payMethodPix,
                              icon: Icons.qr_code_2,
                              label: 'Pix',
                              selected: _method == PaymentMethodKind.pix,
                              onTap: () => setState(() {
                                _method = PaymentMethodKind.pix;
                              }),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _MethodTile(
                              key: AppKeys.payMethodCard,
                              icon: Icons.credit_card,
                              label: 'Cartão',
                              selected: _method == PaymentMethodKind.card,
                              onTap: () {
                                setState(
                                  () => _method = PaymentMethodKind.card,
                                );
                                _loadQuote();
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      AnimatedSwitcher(
                        duration: scapeDuration(
                          context,
                          const Duration(milliseconds: 240),
                        ),
                        child: _method == null
                            ? const Padding(
                                key: Key('pay-method-unset'),
                                padding: EdgeInsets.only(top: 4),
                                child: Text(
                                  'Escolha Pix ou cartão. Nada fica marcado antes.',
                                ),
                              )
                            : _method == PaymentMethodKind.pix
                            ? live
                                  ? const _LivePixHint(
                                      key: Key('pay-pix-panel'),
                                    )
                                  : _PixPanel(
                                      key: const Key('pay-pix-panel'),
                                      code: _samplePixCode,
                                      copied: _copied,
                                      onCopy: () => _copy(_samplePixCode),
                                    )
                            : Column(
                                key: const Key('pay-card-panel'),
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  ReservationPaySummary(
                                    coverAsset: widget.coverAsset,
                                    coverUrl: widget.coverUrl,
                                    houseName: widget.houseName,
                                    houseId: widget.houseId,
                                    roomName: widget.roomName,
                                    totalLabel: formatPrice(_chargedCents),
                                    installmentLabel: installmentChoiceLabel(
                                      _chosenPlan(),
                                    ),
                                    onOpenInstallments: _busy
                                        ? null
                                        : _openInstallments,
                                  ),
                                  const SizedBox(height: 16),
                                  _CardPanel(
                                    cards: cards,
                                    selectedId: _displayedCardId(
                                      cards,
                                      live: live,
                                    ),
                                    entry: _entry,
                                    onOwnCard: live ? _toggleOwn : null,
                                    onSelect: (id) =>
                                        setState(() => _cardId = id),
                                  ),
                                ],
                              ),
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        key: AppKeys.payError,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    FilledButton(
                      key: live ? AppKeys.payCharge : AppKeys.paySimulate,
                      onPressed: _busy ||
                              (_method == null &&
                                  !(_chargedCents == 0 &&
                                      widget.points?.use == true))
                          ? null
                          : _confirm,
                      child: _busy
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                              ),
                            )
                          : Text(
                              _chargedCents == 0 && widget.points?.use == true
                                  ? 'Pagar com pontos'
                                  : _method == null
                                  ? 'Escolha como pagar'
                                  : live
                                  ? (_method == PaymentMethodKind.pix
                                        ? GroupMessages.generatePix
                                        : GroupMessages.payWithCard)
                                  : GroupMessages.simulatePayment,
                            ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _MethodTile extends StatelessWidget {
  const _MethodTile({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: selected ? scheme.primaryContainer : scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: selected ? scheme.primary : scheme.outlineVariant,
          width: selected ? 2 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            children: [
              Icon(icon, color: selected ? scheme.primary : scheme.onSurface),
              if (selected)
                const SizedBox.shrink(key: Key('pay-method-selected')),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: selected ? scheme.primary : scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PixPanel extends StatelessWidget {
  const _PixPanel({
    super.key,
    required this.code,
    required this.copied,
    required this.onCopy,
  });

  final String code;
  final bool copied;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: QrImageView(
              data: code,
              size: 168,
              backgroundColor: Colors.white,
              eyeStyle: const QrEyeStyle(
                eyeShape: QrEyeShape.square,
                color: Colors.black,
              ),
              dataModuleStyle: const QrDataModuleStyle(
                dataModuleShape: QrDataModuleShape.square,
                color: Colors.black,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          GroupMessages.simulatedPixNotice,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              code,
              style: theme.textTheme.bodySmall?.copyWith(height: 1.35),
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: AppKeys.payCopyPix,
            onPressed: onCopy,
            icon: Icon(copied ? Icons.check : Icons.copy),
            label: Text(copied ? 'Código copiado' : 'Copiar código'),
          ),
        ),
      ],
    );
  }
}

class _LivePixHint extends StatelessWidget {
  const _LivePixHint({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      GroupMessages.livePixHint,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        height: 1.35,
      ),
    );
  }
}

class _IssuedPix extends StatelessWidget {
  const _IssuedPix({
    super.key,
    required this.code,
    required this.image,
    required this.copied,
    required this.onCopy,
    this.waiting = false,
  });

  final String code;
  final Uint8List? image;
  final bool copied;
  final bool waiting;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListView(
      key: AppKeys.paySheet,
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
      children: [
        Text(
          'Pagar minha parte',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          GroupMessages.livePixReady,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          GroupMessages.livePixNotice,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 16),
        DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Center(
              child: _PixCodeView(code: code, image: image),
            ),
          ),
        ),
        const SizedBox(height: 8),
        DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              code,
              key: AppKeys.payPixQr,
              style: theme.textTheme.bodySmall?.copyWith(height: 1.35),
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: AppKeys.payCopyPix,
            onPressed: onCopy,
            icon: Icon(copied ? Icons.check : Icons.copy),
            label: Text(copied ? 'Código copiado' : 'Copiar código'),
          ),
        ),
        if (waiting) ...[
          const SizedBox(height: 4),
          Row(
            key: AppKeys.payWaitingPix,
            children: [
              Icon(
                Icons.hourglass_top_rounded,
                size: 20,
                color: scheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Esperando o pagamento. Quando cair, avisamos aqui.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        FilledButton(
          key: AppKeys.payDone,
          onPressed: () => Navigator.pop(context, PaySheetOutcome.dismissed),
          child: const Text('Fechar'),
        ),
      ],
    );
  }
}

class _PixCodeView extends StatelessWidget {
  const _PixCodeView({required this.code, required this.image});

  final String code;
  final Uint8List? image;

  @override
  Widget build(BuildContext context) {
    final bytes = image;
    if (bytes != null) {
      return Image.memory(
        bytes,
        width: 168,
        height: 168,
        gaplessPlayback: true,
        filterQuality: FilterQuality.none,
      );
    }
    return QrImageView(
      data: code,
      size: 168,
      backgroundColor: Colors.white,
      eyeStyle: const QrEyeStyle(
        eyeShape: QrEyeShape.square,
        color: Colors.black,
      ),
      dataModuleStyle: const QrDataModuleStyle(
        dataModuleShape: QrDataModuleShape.square,
        color: Colors.black,
      ),
    );
  }
}

class _CardPanel extends StatelessWidget {
  const _CardPanel({
    required this.cards,
    required this.selectedId,
    required this.entry,
    required this.onSelect,
    this.onOwnCard,
  });

  final List<PaymentMethod> cards;
  final String? selectedId;
  final CardEntryControllers entry;
  final ValueChanged<String> onSelect;
  final ValueChanged<bool>? onOwnCard;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Escolha um cartão salvo ou preencha um novo. '
          'A lista mostra a bandeira e os 4 últimos dígitos.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 10),
        for (final card in cards)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _CardChoice(
              key: card.id == payTestCard.id ? AppKeys.payTestCard : null,
              card: card,
              selected: card.id == selectedId,
              onTap: () => onSelect(card.id),
            ),
          ),
        const SizedBox(height: 8),
        CardEntryFields(controllers: entry, onOwnCard: onOwnCard),
      ],
    );
  }
}

class _CardChoice extends StatelessWidget {
  const _CardChoice({
    super.key,
    required this.card,
    required this.selected,
    required this.onTap,
  });

  final PaymentMethod card;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: selected ? scheme.primaryContainer : scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected ? scheme.primary : scheme.outlineVariant,
          width: selected ? 2 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(Icons.credit_card, color: scheme.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '${card.nickname} · ${cardBrandLabel(card.brand)} •••• ${card.last4}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              if (selected) Icon(Icons.check_circle, color: scheme.primary),
            ],
          ),
        ),
      ),
    );
  }
}
