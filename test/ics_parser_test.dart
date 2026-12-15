import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/features/calendar_sync/domain/elementar_slots.dart';
import 'package:scapematch/features/calendar_sync/domain/ics_event.dart';
import 'package:scapematch/features/calendar_sync/domain/ics_feed.dart';
import 'package:scapematch/features/calendar_sync/domain/ics_parser.dart';
import 'package:scapematch/features/calendar_sync/domain/import_url.dart';

void main() {
  final now = DateTime.utc(2026, 12, 15, 12);

  IcsParseResult parse(String source, {bool includeAllDay = false, int horizonDays = 21}) {
    return parseIcsEvents(
      source,
      IcsParseOptions(
        now: now,
        includeAllDay: includeAllDay,
        horizonDays: horizonDays,
      ),
    );
  }

  test('lê evento em UTC com fim explícito', () {
    final result = parse('''
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:jogo-1
DTSTART:20261215T220000Z
DTEND:20261215T233000Z
SUMMARY:Cliente Silva
END:VEVENT
END:VCALENDAR
''');
    expect(result.events, hasLength(1));
    expect(result.events.single.startsAt, DateTime.utc(2026, 12, 15, 22));
    expect(result.events.single.endsAt, DateTime.utc(2026, 12, 15, 23, 30));
    expect(result.events.single.uid.contains('Cliente'), isFalse);
  });

  test('desdobra linha partida e guarda o UID inteiro', () {
    final result = parse('BEGIN:VCALENDAR\nBEGIN:VEVENT\n'
        'UID:sala\n'
        ' -1\n'
        'DTSTART:20261215T220000Z\n'
        'DTEND:20261215T230000Z\n'
        'END:VEVENT\nEND:VCALENDAR\n');
    expect(result.events.single.uid, startsWith('sala-1|'));
  });

  test('19h em São Paulo vira 22h UTC', () {
    final result = parse('''
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:sp
DTSTART;TZID=America/Sao_Paulo:20261215T190000
DTEND;TZID=America/Sao_Paulo:20261215T203000
END:VEVENT
END:VCALENDAR
''');
    expect(result.events.single.startsAt, DateTime.utc(2026, 12, 15, 22));
    expect(result.events.single.endsAt, DateTime.utc(2026, 12, 15, 23, 30));
  });

  test('hora sem fuso cai no relógio da casa', () {
    final result = parse('''
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:flutuante
DTSTART:20261215T190000
DURATION:PT1H30M
END:VEVENT
END:VCALENDAR
''');
    expect(result.events.single.startsAt, DateTime.utc(2026, 12, 15, 22));
    expect(result.events.single.endsAt, DateTime.utc(2026, 12, 15, 23, 30));
  });

  test('evento livre ou cancelado não ocupa', () {
    final result = parse('''
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:livre
DTSTART:20261215T220000Z
DTEND:20261215T230000Z
TRANSP:TRANSPARENT
END:VEVENT
BEGIN:VEVENT
UID:cancelado
DTSTART:20261216T220000Z
DTEND:20261216T230000Z
STATUS:CANCELLED
END:VEVENT
END:VCALENDAR
''');
    expect(result.events, isEmpty);
  });

  test('dia inteiro fica de fora até a casa pedir', () {
    const source = '''
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:folha
DTSTART;VALUE=DATE:20261220
DTEND;VALUE=DATE:20261221
END:VEVENT
END:VCALENDAR
''';
    expect(parse(source).events, isEmpty);
    final included = parse(source, includeAllDay: true);
    expect(included.events, hasLength(1));
    expect(included.events.single.allDay, isTrue);
    expect(included.events.single.startsAt, DateTime.utc(2026, 12, 20, 3));
    expect(included.events.single.endsAt, DateTime.utc(2026, 12, 21, 3));
  });

  test('recorrência semanal respeita o dia e o EXDATE', () {
    final result = parse('''
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:terca
DTSTART;TZID=America/Sao_Paulo:20261215T190000
DTEND;TZID=America/Sao_Paulo:20261215T203000
RRULE:FREQ=WEEKLY;BYDAY=TU
EXDATE;TZID=America/Sao_Paulo:20261222T190000
END:VEVENT
END:VCALENDAR
''');
    expect(
      result.events.map((event) => event.startsAt).toList(),
      [
        DateTime.utc(2026, 12, 15, 22),
        DateTime.utc(2026, 12, 29, 22),
      ],
    );
  });

  test('fuso desconhecido não vira horário ocupado', () {
    final result = parse('''
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:lisboa
DTSTART;TZID=Europe/Lisbon:20261215T190000
DTEND;TZID=Europe/Lisbon:20261215T203000
END:VEVENT
END:VCALENDAR
''');
    expect(result.events, isEmpty);
    expect(result.skippedUnknownZone, 1);
  });

  test('o feed da sala não leva nome de jogador e escapa vírgula', () {
    final feed = buildReservationFeed(
      roomName: 'Sala, 1',
      reservations: [
        FeedReservation(
          uid: 'grupo-1',
          startsAt: DateTime.utc(2026, 12, 15, 22),
          endsAt: DateTime.utc(2026, 12, 15, 23, 30),
          occupiedSeats: 4,
        ),
      ],
    );
    expect(feed.contains('ATTENDEE'), isFalse);
    expect(feed.contains('Maria'), isFalse);
    expect(feed.contains('SUMMARY:EscapeMatch · Sala\\, 1'), isTrue);
    expect(feed.contains('4 vagas ocupadas'), isTrue);
    expect(feed.contains('DTSTART:20261215T220000Z'), isTrue);
    expect(feed.contains('DTEND:20261215T233000Z'), isTrue);
  });

  test('endereço iCal e Google Agenda', () {
    expect(
      validateFeedUrl(
        CalendarFeedKind.googleCalendar,
        'https://calendar.google.com/calendar/ical/sala/private-abc/basic.ics',
      ),
      isNull,
    );
    expect(
      validateFeedUrl(CalendarFeedKind.ical, 'http://casa.example/agenda.ics'),
      isNotNull,
    );
    expect(
      validateFeedUrl(CalendarFeedKind.ical, 'https://127.0.0.1/agenda.ics'),
      isNotNull,
    );
    expect(
      validateFeedUrl(
        CalendarFeedKind.googleCalendar,
        'https://casa.example/agenda.ics',
      ),
      isNotNull,
    );
  });

  test('slot da Elementar ocupa quando há bloqueio ou reserva', () {
    expect(elementarSlotIsBusy(blocked: true, hasBooking: false), isTrue);
    expect(elementarSlotIsBusy(blocked: false, hasBooking: true), isTrue);
    expect(elementarSlotIsBusy(blocked: false, hasBooking: false), isFalse);
    expect(
      elementarSlotStart('2026-12-15', '19:00'),
      DateTime.utc(2026, 12, 15, 22),
    );
    expect(elementarSlotStart('15/12/2026', '19h'), isNull);
  });
}
