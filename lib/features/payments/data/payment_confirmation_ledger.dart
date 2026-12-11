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
  });

  final String chargeId;
  final int amountCents;
  final String roomName;
  final String houseName;
  final DateTime? startsAt;
  final String groupId;

  /// Vaga de convidado paga por quem convidou. Nulo na própria vaga.
  final String? guestMemberId;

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
    );
  }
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
/// Safari do iPhone. A chave leva o id da conta para não misturar quem
/// entrou depois no mesmo navegador.
class PaymentConfirmationLedger extends ChangeNotifier {
  PaymentConfirmationLedger({this._userId = ''});

  static const seenPrefix = 'payment_confirmation_seen.';
  static const pendingPrefix = 'payment_confirmation_pending.';
  static const maxSeen = 200;

  String _userId;
  final List<String> _seenOrder = [];
  final Set<String> _seen = {};
  final Map<String, AwaitingPayment> _pending = {};
  final Set<String> _covered = {};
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

  /// Troca a conta e junta o que já estava na memória com o que estava salvo.
  Future<void> bindUser(String userId) async {
    final next = userId.trim();
    if (next.isEmpty) {
      await load();
      return;
    }
    if (next == _userId && _loaded) return;
    _userId = next;
    _loaded = false;
    _loading = null;
    await load();
  }

  /// Espera um Pix ou a captura do cartão. Ignora cobrança já avisada.
  void track(AwaitingPayment payment) {
    final id = payment.chargeId.trim();
    if (id.isEmpty || _seen.contains(id)) return;
    _pending[id] = payment.chargeId == id
        ? payment
        : AwaitingPayment(
            chargeId: id,
            amountCents: payment.amountCents,
            roomName: payment.roomName,
            houseName: payment.houseName,
            startsAt: payment.startsAt,
            groupId: payment.groupId,
            guestMemberId: payment.guestMemberId,
          );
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
    if (!_loaded) {
      final loading = _loading;
      if (loading != null) {
        _writes = _writes.then((_) => loading.then((_) => _write()));
      }
      return;
    }
    _writes = _writes.then((_) => _write());
  }

  Future<void> _write() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_seenKey, List<String>.of(_seenOrder));
      final pending = [
        for (final payment in _pending.values)
          if (!_seen.contains(payment.chargeId)) payment.toJson(),
      ];
      if (pending.isEmpty) {
        await prefs.remove(_pendingKey);
      } else {
        await prefs.setString(_pendingKey, jsonEncode(pending));
      }
    } on Object {
      // A próxima abertura tenta de novo. Nesta sessão o aviso segue.
    }
  }
}
