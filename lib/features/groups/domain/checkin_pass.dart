import 'dart:typed_data';

import 'package:dominio/dominio.dart';

enum CheckinPassStatus {
  ready,
  checkedIn,
  unpaid,
  refunded,
  cancelled,
  seatCancelled,
  notMember,
  unavailable,
}

class CheckinPass {
  const CheckinPass({
    required this.status,
    this.payload,
    this.shortCode,
    this.checkedIn = false,
    this.elapsedSeconds,
    this.escaped,
    this.photoUrl,
    this.photoBytes,
    this.message,
  });

  final CheckinPassStatus status;
  final String? payload;
  final String? shortCode;
  final bool checkedIn;
  final int? elapsedSeconds;
  final bool? escaped;
  final String? photoUrl;
  final Uint8List? photoBytes;
  final String? message;

  bool get showsCode =>
      payload != null &&
      shortCode != null &&
      (status == CheckinPassStatus.ready ||
          status == CheckinPassStatus.checkedIn);

  bool get hasResult => elapsedSeconds != null && escaped != null;

  bool get hasPhoto =>
      (photoUrl != null && photoUrl!.isNotEmpty) ||
      (photoBytes != null && photoBytes!.isNotEmpty);

  factory CheckinPass.fromRpc(
    Map<String, dynamic> json, {
    String? photoUrl,
  }) {
    final status = _status(json['status'] as String?);
    final payload = json['payload'] as String?;
    final shortCode = json['short_code'] as String?;
    return CheckinPass(
      status: status,
      payload: payload,
      shortCode: shortCode,
      checkedIn: json['checked_in'] == true,
      elapsedSeconds: _seconds(json['elapsed_seconds']),
      escaped: json['escaped'] is bool ? json['escaped'] as bool : null,
      photoUrl: photoUrl,
    );
  }
}

CheckinPassStatus _status(String? raw) {
  return switch (raw) {
    'ready' => CheckinPassStatus.ready,
    'checked_in' => CheckinPassStatus.checkedIn,
    'unpaid' => CheckinPassStatus.unpaid,
    'refunded' => CheckinPassStatus.refunded,
    'cancelled' => CheckinPassStatus.cancelled,
    'seat_cancelled' => CheckinPassStatus.seatCancelled,
    'not_member' => CheckinPassStatus.notMember,
    _ => CheckinPassStatus.unavailable,
  };
}

int? _seconds(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    return int.tryParse(value);
  }
  return null;
}

String checkinPassStatusLabel(CheckinPassStatus status) {
  return switch (status) {
    CheckinPassStatus.ready => 'Check-in pendente',
    CheckinPassStatus.checkedIn => 'Check-in feito',
    CheckinPassStatus.unpaid => 'O código aparece depois do pagamento',
    CheckinPassStatus.refunded => 'Reserva estornada',
    CheckinPassStatus.cancelled => 'Reserva cancelada',
    CheckinPassStatus.seatCancelled => 'Esta vaga não está mais na sessão',
    CheckinPassStatus.notMember => 'Este código não é da sua reserva',
    CheckinPassStatus.unavailable => 'Não foi possível abrir o check-in',
  };
}

/// Texto da lembrança. O PDF fica em ASCII; a tela usa o português.
List<String> checkinSouvenirLines({
  required String playerName,
  required String roomName,
  required String houseName,
  required String whenLabel,
  required int elapsedSeconds,
  required bool escaped,
}) {
  return [
    'EscapeMatch',
    'Lembranca da sessao',
    'Jogador: $playerName',
    'Sala: $roomName',
    'Casa: $houseName',
    'Quando: $whenLabel',
    'Tempo: ${formatCheckinElapsed(elapsedSeconds)}',
    'Resultado: ${escaped ? 'Escapou' : 'Nao escapou'}',
  ];
}
