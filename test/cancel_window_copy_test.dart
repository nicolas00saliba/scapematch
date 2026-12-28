import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/features/groups/domain/group_rules.dart';
import 'package:scapematch/features/groups/domain/participant.dart';
import 'package:scapematch/features/groups/domain/attendance.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';

void main() {
  test('textos de 6 h usam a janela da sala', () {
    expect(GroupMessages.cancelHours(const Duration(hours: 6)), 6);
    expect(
      GroupMessages.leaveWithoutRefundBodyFor(6),
      contains('menos de 6 horas'),
    );
    expect(GroupMessages.cannotDeleteYetFor(6), 'Exclusão bloqueada (menos de 6 h)');
    expect(GroupMessages.paymentPolicy(closed: true, hours: 6), contains('6 h'));
    expect(GroupMessages.cancelWindowLabel(6), contains('6 h'));
    expect(GroupMessages.leaveWithoutRefundBody, contains('menos de 2 horas'));
  });

  test('organizador da sala de 6 h não exclui com 5 h', () {
    final start = DateTime.utc(2026, 12, 29, 20);
    expect(
      GroupRules.canDeleteGroup(
        startsAt: start,
        now: start.subtract(const Duration(hours: 5)),
        window: const Duration(hours: 6),
      ),
      isFalse,
    );
    expect(
      GroupRules.canDeleteGroup(
        startsAt: start,
        now: start.subtract(const Duration(hours: 6)),
        window: const Duration(hours: 6),
      ),
      isTrue,
    );
    expect(
      GroupRules.canDeleteGroup(
        startsAt: start,
        now: start.subtract(const Duration(hours: 3)),
      ),
      isTrue,
    );
  });

  test('rótulo de reembolso lê as horas pedidas', () {
    const person = Participant(
      id: 'p1',
      userId: 'u1',
      displayName: 'Jog',
      isCreator: false,
      isLocalUser: true,
      attendance: AttendanceStatus.cancelled,
      refundReason: RefundReason.cancelledTooLate,
    );
    expect(
      GroupMessages.refundLabel(person, hours: 6),
      contains('menos de 6 horas'),
    );
    expect(GroupMessages.refundLabel(person), contains('menos de 2 horas'));
  });
}
