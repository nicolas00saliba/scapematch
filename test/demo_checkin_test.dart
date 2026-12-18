import 'package:dominio/dominio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/groups/domain/attendance.dart';
import 'package:scapematch/features/groups/domain/demo_checkin.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/domain/participant.dart';

void main() {
  final start = DateTime.utc(2026, 12, 18, 19);
  final ana = _person('ana', paid: true);
  final bia = _person('bia', paid: true, refund: RefundStatus.refunded);
  final house = _group(
    id: 'grupo-casa',
    houseId: 'casa',
    startsAt: start,
    people: [ana, bia],
  );
  final other = _group(
    id: 'grupo-outra',
    houseId: 'outra',
    startsAt: start,
    people: [_person('lia', paid: true)],
  );

  test('QR válido, repetido, estornado e de outra casa', () {
    final token = demoCheckinToken(house.id, 'ana');
    final code = checkinPayload(token);
    final first = decideDemoCheckin(
      houseId: 'casa',
      rawCode: code,
      groups: [house, other],
      now: start,
      checkedIn: {},
    );
    expect(first.status, CheckinRedeemStatus.checkedIn);
    expect(first.playerName, 'Ana');
    expect(first.markKey, 'grupo-casa|ana');

    final again = decideDemoCheckin(
      houseId: 'casa',
      rawCode: demoCheckinShortCode(token),
      groups: [house, other],
      now: start,
      checkedIn: {first.markKey!},
    );
    expect(again.status, CheckinRedeemStatus.already);

    final refunded = decideDemoCheckin(
      houseId: 'casa',
      rawCode: checkinPayload(demoCheckinToken(house.id, 'bia')),
      groups: [house, other],
      now: start,
      checkedIn: {},
    );
    expect(refunded.status, CheckinRedeemStatus.refunded);

    final wrong = decideDemoCheckin(
      houseId: 'casa',
      rawCode: checkinPayload(demoCheckinToken(other.id, 'lia')),
      groups: [house, other],
      now: start,
      checkedIn: {},
    );
    expect(wrong.status, CheckinRedeemStatus.wrongHouse);

    final early = decideDemoCheckin(
      houseId: 'casa',
      rawCode: code,
      groups: [house],
      now: start.subtract(const Duration(minutes: 5)),
      checkedIn: {},
    );
    expect(early.status, CheckinRedeemStatus.sessionNotStarted);
  });
}

Participant _person(
  String id, {
  required bool paid,
  RefundStatus refund = RefundStatus.none,
}) {
  return Participant(
    id: id,
    userId: id,
    displayName: id == 'ana'
        ? 'Ana'
        : id == 'bia'
        ? 'Bia'
        : 'Lia',
    isCreator: false,
    isLocalUser: false,
    payment: paid ? PaymentStatus.paid : PaymentStatus.pending,
    refund: refund,
  );
}

Group _group({
  required String id,
  required String houseId,
  required DateTime startsAt,
  required List<Participant> people,
}) {
  return Group(
    id: id,
    cityId: 'curitiba',
    cityName: 'Curitiba',
    houseId: houseId,
    houseName: 'Casa',
    neighborhood: 'Centro',
    roomId: 'sala',
    roomName: 'Sala do QR',
    roomTheme: '',
    roomCapacity: 6,
    durationMinutes: 60,
    difficulty: Difficulty.medium,
    slotId: 'slot',
    startsAt: startsAt,
    filledSpots: people.length,
    totalSpots: 6,
    participants: people,
    priceCents: 10000,
  );
}
