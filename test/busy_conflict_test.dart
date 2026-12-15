import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/features/calendar_sync/domain/busy_conflict.dart';

void main() {
  final busy = [
    TimeWindow(
      DateTime.utc(2026, 12, 15, 22),
      DateTime.utc(2026, 12, 15, 23, 30),
    ),
  ];

  test('horário que só encosta no ocupado continua livre', () {
    final next = TimeWindow(
      DateTime.utc(2026, 12, 15, 23, 30),
      DateTime.utc(2026, 12, 16, 1),
    );
    final previous = TimeWindow(
      DateTime.utc(2026, 12, 15, 20, 30),
      DateTime.utc(2026, 12, 15, 22),
    );
    expect(slotHitsBusy(next, busy), isFalse);
    expect(slotHitsBusy(previous, busy), isFalse);
  });

  test('horário que invade o ocupado é recusado', () {
    final overlapping = TimeWindow(
      DateTime.utc(2026, 12, 15, 23),
      DateTime.utc(2026, 12, 16, 0, 30),
    );
    final covering = TimeWindow(
      DateTime.utc(2026, 12, 15, 21),
      DateTime.utc(2026, 12, 16, 0),
    );
    expect(slotHitsBusy(overlapping, busy), isTrue);
    expect(slotHitsBusy(covering, busy), isTrue);
    expect(slotHitsBusy(overlapping, const []), isFalse);
  });
}
