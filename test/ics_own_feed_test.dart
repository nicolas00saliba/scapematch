import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/features/calendar_sync/domain/ics_event.dart';
import 'package:scapematch/features/calendar_sync/domain/ics_parser.dart';

void main() {
  test('reserva publicada pelo EscapeMatch não volta como horário ocupado', () {
    final result = parseIcsEvents('''
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:grupo-1@escapematch.com.br
DTSTART:20261215T220000Z
DTEND:20261215T233000Z
END:VEVENT
BEGIN:VEVENT
UID:GRUPO-2@EscapeMatch.com.br
DTSTART:20261216T220000Z
DTEND:20261216T233000Z
END:VEVENT
BEGIN:VEVENT
UID:cliente-fora
DTSTART:20261217T220000Z
DTEND:20261217T233000Z
END:VEVENT
END:VCALENDAR
''', IcsParseOptions(now: DateTime.utc(2026, 12, 15, 12)));

    expect(result.events, hasLength(1));
    expect(result.events.single.uid, startsWith('cliente-fora|'));
    expect(result.skippedUnknownZone, 0);
  });
}
