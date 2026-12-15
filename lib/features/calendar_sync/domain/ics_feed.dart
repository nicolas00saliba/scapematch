import 'dart:convert';

/// Reserva do EscapeMatch que entra no feed da sala.
///
/// Sem nome, e-mail ou telefone de jogador. O link da agenda pode ser
/// lido por quem o assina.
class FeedReservation {
  const FeedReservation({
    required this.uid,
    required this.startsAt,
    required this.endsAt,
    required this.occupiedSeats,
  });

  final String uid;
  final DateTime startsAt;
  final DateTime endsAt;
  final int occupiedSeats;
}

/// Calendário iCal só com as reservas desta sala no EscapeMatch.
String buildReservationFeed({
  required String roomName,
  required List<FeedReservation> reservations,
  DateTime? stampedAt,
}) {
  final stamp = _utcStamp(stampedAt ?? DateTime.utc(2026, 12, 15, 12));
  final lines = <String>[
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//EscapeMatch//Agenda da sala//PT',
    'CALSCALE:GREGORIAN',
    'METHOD:PUBLISH',
    'X-WR-CALNAME:${_escape('EscapeMatch · $roomName')}',
  ];
  for (final reservation in reservations) {
    final seats = reservation.occupiedSeats < 0 ? 0 : reservation.occupiedSeats;
    final summary = 'EscapeMatch · $roomName';
    final description = seats == 1
        ? 'Reserva no EscapeMatch. 1 vaga ocupada.'
        : 'Reserva no EscapeMatch. $seats vagas ocupadas.';
    lines.addAll([
      'BEGIN:VEVENT',
      'UID:${_escape(reservation.uid)}@escapematch.com.br',
      'DTSTAMP:$stamp',
      'DTSTART:${_utcStamp(reservation.startsAt)}',
      'DTEND:${_utcStamp(reservation.endsAt)}',
      'SUMMARY:${_escape(summary)}',
      'DESCRIPTION:${_escape(description)}',
      'STATUS:CONFIRMED',
      'TRANSP:OPAQUE',
      'END:VEVENT',
    ]);
  }
  lines.add('END:VCALENDAR');
  return lines.map(_fold).join('\r\n');
}

String _utcStamp(DateTime instant) {
  final utc = instant.toUtc();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${utc.year.toString().padLeft(4, '0')}${two(utc.month)}${two(utc.day)}'
      'T${two(utc.hour)}${two(utc.minute)}${two(utc.second)}Z';
}

String _escape(String value) {
  return value
      .replaceAll('\\', '\\\\')
      .replaceAll('\n', '\\n')
      .replaceAll(',', '\\,')
      .replaceAll(';', '\\;');
}

String _fold(String line) {
  final bytes = utf8.encode(line);
  if (bytes.length <= 75) return line;
  final out = StringBuffer();
  var start = 0;
  var budget = 75;
  while (start < bytes.length) {
    var end = start + budget;
    if (end > bytes.length) end = bytes.length;
    while (end > start && end < bytes.length && (bytes[end] & 0xC0) == 0x80) {
      end--;
    }
    if (end == start) end = start + budget;
    if (start > 0) out.write('\r\n ');
    out.write(utf8.decode(bytes.sublist(start, end)));
    start = end;
    budget = 74;
  }
  return out.toString();
}
