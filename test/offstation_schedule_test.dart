import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/features/calendar_sync/domain/offstation_schedule.dart';

void main() {
  test('GC_marked ocupa o horário mesmo com blocked falso', () {
    expect(offstationSlotIsBusy(blocked: false, gcMarked: true), isTrue);
    expect(offstationSlotIsBusy(blocked: true, gcMarked: false), isTrue);
    expect(offstationSlotIsBusy(blocked: false, gcMarked: false), isFalse);
    expect(
      offstationSlotStart('2026-12-16', '14:00'),
      DateTime.utc(2026, 12, 16, 17),
    );
    expect(offstationSlotStart('2026-02-31', '14:00'), isNull);
  });

  test('a virada de mês e de ano entra na busca', () {
    expect(
      offstationMonths(
        DateTime.utc(2026, 12, 31, 23, 30),
        7,
      ).map((month) => '${month.year}-${month.month}'),
      ['2026-12', '2027-1'],
    );
    expect(
      offstationMonths(
        DateTime.utc(2026, 12, 31, 2),
        1,
      ).map((month) => '${month.year}-${month.month}'),
      ['2026-12'],
    );
    expect(
      offstationMonths(
        DateTime.utc(2027, 1, 1, 2, 30),
        1,
      ).map((month) => '${month.year}-${month.month}'),
      ['2026-12', '2027-1'],
    );
  });

  test('atividade nova fica de fora das salas já ligadas', () {
    final pending = offstationUnmapped(
      const [
        OffstationActivity(pk: '9', title: 'Sala Operação Rússia'),
        OffstationActivity(pk: '388', title: 'Desafio Puzzle Room'),
      ],
      const ['9', '61', '121', '1010'],
    );
    expect(pending.map((item) => item.pk), ['388']);
  });

  test('intervalo menor que 15 minutos não liga a Offstation', () {
    expect(
      validateOffstationLink(
        fantasyName: 'puzzle-room-curitiba',
        pkAdventure: '9',
        intervalMinutes: 5,
      ),
      'A Offstation pede no mínimo 15 minutos entre buscas.',
    );
    expect(
      validateOffstationLink(
        fantasyName: 'Puzzle Room',
        pkAdventure: '9',
        intervalMinutes: 15,
      ),
      'Informe o nome da casa na Offstation e o código da sala.',
    );
    expect(
      validateOffstationLink(
        fantasyName: 'puzzle-room-curitiba',
        pkAdventure: '9',
        intervalMinutes: 15,
      ),
      isNull,
    );
  });
}
