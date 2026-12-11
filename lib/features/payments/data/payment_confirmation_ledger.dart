import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Cobrança que a pessoa gerou e ainda não viu como paga.
///
/// O texto do aviso não mora aqui: a tela reabre o mesmo
/// [PaymentConfirmedView] com estes dados.
class AwaitingPayment {
  const AwaitingPayment({
    required this.chargeId,
    required this.amountCents,
    this.roomName = '',
    this.houseName = '',
    this.startsAt,
    this.groupId = '',
    this.guestMemberId,
    this.trackedAt,
    this.authorized = false,
  });

  final String chargeId;
  final int amountCents;
  final String roomName;
  final String houseName;
  final DateTime? startsAt;
  final String groupId;

  /// Vaga de convidado paga por quem convidou. Nulo na própria vaga.
  final String? guestMemberId;

  /// Quando esta conta passou a acompanhar a cobrança.
  final DateTime? trackedAt;

  /// Cartão só autorizado. O Pix pendente fica falso.
  final bool authorized;

  Map<String, Object?> toJson() {
    return {
      'id': chargeId,
      'cents': amountCents,
      'room': roomName,
      'house': houseName,
      if (startsAt != null) 'starts': startsAt!.toIso8601String(),
      if (groupId.isNotEmpty) 'group': groupId,
      if (guestMemberId != null && guestMemberId!.isNotEmpty)
        'guest': guestMemberId,
      if (trackedAt != null) 'at': trackedAt!.toIso8601String(),
      if (authorized) 'hold': true,
    };
  }

  static AwaitingPayment? parse(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString().trim() ?? '';
    if (id.isEmpty) return null;
    final cents = raw['cents'];
    final amount = cents is int ? cents : int.tryParse('$cents') ?? 0;
    final starts = DateTime.tryParse(raw['starts']?.toString() ?? '');
    final guest = raw['guest']?.toString().trim() ?? '';
    return AwaitingPayment(
      chargeId: id,
      amountCents: amount < 0 ? 0 : amount,
      roomName: raw['room']?.toString() ?? '',
      houseName: raw['house']?.toString() ?? '',
      startsAt: starts,
      groupId: raw['group']?.toString() ?? '',
      guestMemberId: guest.isEmpty ? null : guest,
      trackedAt: DateTime.tryParse(raw['at']?.toString() ?? ''),
      authorized: raw['hold'] == true,
    );
  }
}

/// O que fazer com uma cobrança acompanhada.
enum PaymentWatchAction { wait, drop, show }

/// Pix pendente sai da fila depois de um dia. Cartão só autorizado, depois
/// de dois. São tetos técnicos da consulta, não regra de estorno nem de
/// captura: a vaga no grupo continua com o status de verdade.
const pendingChargeWatchLimit = Duration(hours: 24);
const authorizedChargeWatchLimit = Duration(hours: 48);

/// Leituras seguidas sem a cobrança na conta. Aí ela sai da fila.
const missingChargeReads = 3;

/// Intervalo da consulta com o app em primeiro plano: 4s, 10s, 30s e 60s.
const paymentConfirmationBackoff = <Duration>[
  Duration(seconds: 4),
  Duration(seconds: 10),
  Duration(seconds: 30),
  Duration(seconds: 60),
];

bool chargeWatchExpired({
  required bool authorized,
  required DateTime? trackedAt,
  required DateTime now,
}) {
  final at = trackedAt;
  if (at == null) return false;
  final limit = authorized
      ? authorizedChargeWatchLimit
      : pendingChargeWatchLimit;
  return now.difference(at) > limit;
}

PaymentWatchAction paymentWatchAction({
  required String? status,
  required int misses,
  required bool authorized,
  required DateTime? trackedAt,
  required DateTime now,
}) {
  if (status == 'paid') return PaymentWatchAction.show;
  if (status == 'failed' || status == 'cancelled' || status == 'refunded') {
    return PaymentWatchAction.drop;
  }
  if (chargeWatchExpired(
    authorized: authorized,
    trackedAt: trackedAt,
    now: now,
  )) {
    return PaymentWatchAction.drop;
  }
  if (status == null) {
    return misses >= missingChargeReads
        ? PaymentWatchAction.drop
        : PaymentWatchAction.wait;
  }
  return PaymentWatchAction.wait;
}

final paymentConfirmationLedgerProvider = Provider<PaymentConfirmationLedger>((
  ref,
) {
  final ledger = PaymentConfirmationLedger();
  ref.onDispose(ledger.dispose);
  return ledger;
});

/// Ids já avisados e cobranças ainda em aberto, neste aparelho.
///
/// Na web o [SharedPreferences] usa o localStorage do domínio, inclusive no
/// Safari do iPhone. Cada conta tem a própria chave. Trocar de conta ou sair
/// zera a memória: nada da conta anterior entra na chave da conta nova.
class PaymentConfirmationLedger extends ChangeNotifier {
  PaymentConfirmationLedger({this._userId = '', DateTime Function()? now})
    : _now = now ?? DateTime.now;

  static const seenPrefix = 'payment_confirmation_seen.';
  static const pendingPrefix = 'payment_confirmation_pending.';
  static const maxSeen = 200;

  String _userId;
  final DateTime Function() _now;
  final List<String> _seenOrder = [];
  final Set<String> _seen = {};
  final Map<String, AwaitingPayment> _pending = {};
  final Set<String> _covered = {};
  final Map<String, int> _misses = {};
  var _loaded = false;
  Future<void>? _loading;
  Future<void> _writes = Future<void>.value();

  String get userId => _userId;

  bool isSeen(String chargeId) => _seen.contains(chargeId);

  bool isCovered(String chargeId) => _covered.contains(chargeId);

  /// Cobranças que podem abrir o aviso agora. A folha de pagamento cobre
  /// a sua enquanto ela ainda está na tela.
  List<AwaitingPayment> get uncovered {
    return [
      for (final payment in _pending.values)
        if (!_seen.contains(payment.chargeId) &&
            !_covered.contains(payment.chargeId))
          payment,
    ];
  }

  Future<void> load() {
    return _loading ??= _read();
  }

  int misses(String chargeId) => _misses[chargeId] ?? 0;

  void noteMiss(String chargeId) {
    if (chargeId.isEmpty) return;
    _misses[chargeId] = misses(chargeId) + 1;
  }

  void clearMiss(String chargeId) {
    _misses.remove(chargeId);
  }

  /// Sai da sessão atual e carrega só o que está salvo para [userId].
  ///
  /// Vazio é logout: a memória some e a consulta para. O que já estava
  /// gravado na chave da conta anterior permanece lá, para quando ela voltar.
  Future<void> bindUser(String userId) async {
    final next = userId.trim();
    if (next == _userId && _loaded) return;
    _seenOrder.clear();
    _seen.clear();
    _pending.clear();
    _covered.clear();
    _misses.clear();
    _userId = next;
    _loaded = false;
    _loading = null;
    if (next.isEmpty) {
      _loaded = true;
      notifyListeners();
      return;
    }
    await load();
    notifyListeners();
  }

  /// Espera um Pix ou a captura do cartão. Ignora cobrança já avisada.
  /// Sem conta logada, não grava: não há chave anônima para vazar depois.
  void track(AwaitingPayment payment) {
    final id = payment.chargeId.trim();
    if (_userId.isEmpty || id.isEmpty || _seen.contains(id)) return;
    _pending[id] = AwaitingPayment(
      chargeId: id,
      amountCents: payment.amountCents,
      roomName: payment.roomName,
      houseName: payment.houseName,
      startsAt: payment.startsAt,
      groupId: payment.groupId,
      guestMemberId: payment.guestMemberId,
      trackedAt: payment.trackedAt ?? _now(),
      authorized: payment.authorized,
    );
    _misses.remove(id);
    _persist();
    notifyListeners();
  }

  void cover(String chargeId) {
    if (chargeId.isEmpty) return;
    if (_covered.add(chargeId)) notifyListeners();
  }

  void uncover(String chargeId) {
    if (_covered.remove(chargeId)) notifyListeners();
  }

  /// Marca o aviso como visto. Falso se esta cobrança já tinha sido avisada.
  bool claim(String chargeId) {
    final id = chargeId.trim();
    if (id.isEmpty) return false;
    _pending.remove(id);
    _covered.remove(id);
    if (_seen.contains(id)) return false;
    _seen.add(id);
    _seenOrder.add(id);
    while (_seenOrder.length > maxSeen) {
      _seen.remove(_seenOrder.removeAt(0));
    }
    _persist();
    notifyListeners();
    return true;
  }

  /// A cobrança morreu (falhou, cancelou ou estornou). Não avisa.
  void drop(String chargeId) {
    final removed = _pending.remove(chargeId) != null;
    _covered.remove(chargeId);
    _misses.remove(chargeId);
    if (!removed) return;
    _persist();
    notifyListeners();
  }

  Future<void> flush() => _writes;

  String get _seenKey => '$seenPrefix$_userId';

  String get _pendingKey => '$pendingPrefix$_userId';

  Future<void> _read() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final id in prefs.getStringList(_seenKey) ?? const <String>[]) {
        if (id.isEmpty || !_seen.add(id)) continue;
        _seenOrder.add(id);
      }
      final raw = prefs.getString(_pendingKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            final payment = AwaitingPayment.parse(item);
            if (payment == null || _seen.contains(payment.chargeId)) continue;
            _pending.putIfAbsent(payment.chargeId, () => payment);
          }
        }
      }
    } on Object {
      // Sem localStorage, a memória desta sessão ainda avisa.
    }
    while (_seenOrder.length > maxSeen) {
      _seen.remove(_seenOrder.removeAt(0));
    }
    _loaded = true;
  }

  void _persist() {
    final snap = _capture();
    if (snap == null) return;
    if (!_loaded) {
      final loading = _loading;
      if (loading == null) return;
      _writes = _writes.then((_) async {
        await loading;
        await _writeSnap(snap);
      });
      return;
    }
    _writes = _writes.then((_) => _writeSnap(snap));
  }

  _LedgerSnap? _capture() {
    if (_userId.isEmpty) return null;
    return _LedgerSnap(
      userId: _userId,
      seen: List<String>.of(_seenOrder),
      pending: [
        for (final payment in _pending.values)
          if (!_seen.contains(payment.chargeId)) payment.toJson(),
      ],
    );
  }

  Future<void> _writeSnap(_LedgerSnap snap) async {
    if (snap.userId.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('$seenPrefix${snap.userId}', snap.seen);
      final key = '$pendingPrefix${snap.userId}';
      if (snap.pending.isEmpty) {
        await prefs.remove(key);
      } else {
        await prefs.setString(key, jsonEncode(snap.pending));
      }
    } on Object {
      // A próxima abertura tenta de novo. Nesta sessão o aviso segue.
    }
  }
}

class _LedgerSnap {
  const _LedgerSnap({
    required this.userId,
    required this.seen,
    required this.pending,
  });

  final String userId;
  final List<String> seen;
  final List<Map<String, Object?>> pending;
}
