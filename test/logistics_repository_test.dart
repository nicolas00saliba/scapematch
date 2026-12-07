import 'package:dominio/dominio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/data/fake_database.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/features/groups/data/fake_group_repository.dart';
import 'package:scapematch/features/groups/domain/attendance.dart';
import 'package:scapematch/features/groups/domain/create_group_request.dart';
import 'package:scapematch/features/groups/domain/group_outcomes.dart';
import 'package:scapematch/features/groups/domain/group_rules.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';

import 'support/sample_clock.dart';

void main() {
  late FakeDatabase database;
  late FakeGroupRepository groups;
  late FixedClock clock;

  setUp(() {
    clock = loadSampleClock();
    database = loadSampleDatabase();
    groups = FakeGroupRepository(
      database,
      clock: clock,
      latency: Duration.zero,
    );
  });

  test(
    'each city has one session inside the refund window and one outside',
    () {
      for (final cityId in [SampleIds.curitiba, 'florianopolis']) {
        final cityGroups = database.groups.where(
          (group) => group.cityId == cityId,
        );
        expect(cityGroups.length, greaterThanOrEqualTo(2), reason: cityId);
        final soon = cityGroups.where(
          (group) =>
              group.startsAt.isAfter(sampleNow) &&
              group.startsAt.difference(sampleNow) <= GroupRules.refundDeadline,
        );
        final later = cityGroups.where(
          (group) =>
              group.startsAt.difference(sampleNow) > GroupRules.refundDeadline,
        );
        expect(soon, hasLength(1), reason: cityId);
        expect(soon.single.isAlmostFull, isTrue, reason: cityId);
        expect(later, isNotEmpty, reason: cityId);
        for (final group in later) {
          expect(
            GroupRules.sessionsOverlap(
              startA: soon.single.startsAt,
              durationA: Duration(minutes: soon.single.durationMinutes),
              startB: group.startsAt,
              durationB: Duration(minutes: group.durationMinutes),
            ),
            isFalse,
            reason: cityId,
          );
        }
      }
    },
  );

  test('joining inside the window and then leaving does not refund', () async {
    final before = await groups.getById(SampleIds.groupSpMetroAlmost);
    expect(
      before!.startsAt.difference(sampleNow) <= GroupRules.refundDeadline,
      isTrue,
    );
    clock.instant = before.startsAt.subtract(const Duration(minutes: 90));

    final joined = await groups.join(
      SampleIds.groupSpMetroAlmost,
      participantUserId: 'user-local',
      participantName: 'Você',
    );
    final entered = joined as JoinSuccess;
    expect(entered.group.filledSpots, before.filledSpots);
    expect(
      entered.group.participantForUser('user-local')!.payment,
      PaymentStatus.pending,
    );
    await _pay(groups, SampleIds.groupSpMetroAlmost, 'user-local');
    expect(
      (await groups.getById(SampleIds.groupSpMetroAlmost))!.filledSpots,
      before.filledSpots + 1,
    );

    final left = await groups.leave(
      SampleIds.groupSpMetroAlmost,
      userId: 'user-local',
    );
    expect(left, isA<LeaveGroupSuccess>());
    final group = (left as LeaveGroupSuccess).group;
    final me = group.participantForUser('user-local')!;
    expect(me.attendance, AttendanceStatus.cancelled);
    expect(me.refund, RefundStatus.denied);
    expect(me.refundReason, RefundReason.cancelledTooLate);
    expect(group.filledSpots, before.filledSpots);

    final again = await groups.join(
      SampleIds.groupSpMetroAlmost,
      participantUserId: 'user-local',
      participantName: 'Você',
    );
    expect(again, isA<JoinFailure>());
    expect((again as JoinFailure).reason, JoinFailureReason.membershipClosed);

    final takenBySomeoneElse = await groups.join(
      SampleIds.groupSpMetroAlmost,
      participantUserId: 'user-other',
      participantName: 'Outra',
      markAsLocalUser: false,
    );
    expect(takenBySomeoneElse, isA<JoinSuccess>());
    await _pay(groups, SampleIds.groupSpMetroAlmost, 'user-other');
    expect(
      (await groups.getById(SampleIds.groupSpMetroAlmost))!.filledSpots,
      before.filledSpots + 1,
    );
  });

  test('leaving at least two hours ahead refunds and frees the seat', () async {
    final before = await groups.getById(SampleIds.groupSpCoberturaOpen);
    final joined = await groups.join(
      SampleIds.groupSpCoberturaOpen,
      participantUserId: 'user-local',
      participantName: 'Você',
    );
    expect(joined, isA<JoinSuccess>());
    await _pay(groups, SampleIds.groupSpCoberturaOpen, 'user-local');

    final left = await groups.leave(
      SampleIds.groupSpCoberturaOpen,
      userId: 'user-local',
    );
    final group = (left as LeaveGroupSuccess).group;
    final me = group.participantForUser('user-local')!;
    expect(me.payment, PaymentStatus.released);
    expect(me.refundReason, RefundReason.holdReleased);
    expect(group.filledSpots, before!.filledSpots);
    expect(group.openSeats, before.openSeats);
  });

  test('exactly two hours refunds and one minute less does not', () async {
    await _expectRefund(
      groups,
      database,
      sampleNow.add(const Duration(hours: 2)),
      RefundStatus.none,
      RefundReason.holdReleased,
    );
    await _expectRefund(
      groups,
      database,
      sampleNow.add(const Duration(hours: 2, minutes: 1)),
      RefundStatus.none,
      RefundReason.holdReleased,
    );
    await _expectRefund(
      groups,
      database,
      sampleNow.add(const Duration(hours: 1, minutes: 59)),
      RefundStatus.none,
      RefundReason.holdReleased,
    );
  });

  test(
    'the creator cannot leave and deletes with a full refund inside the window',
    () async {
      final created = await groups.create(
        _request(
          extraSpots: 2,
          creatorUserId: 'user-ana',
          creatorDisplayName: 'Ana',
        ),
      );
      final group = (created as CreateGroupSuccess).group;
      database.groups[database.groups.indexWhere(
        (item) => item.id == group.id,
      )] = group.copyWith(
        startsAt: sampleNow.add(const Duration(hours: 3)),
      );

      final guest = await groups.join(
        group.id,
        participantUserId: 'user-bia',
        participantName: 'Bia',
        markAsLocalUser: false,
      );
      expect(guest, isA<JoinSuccess>());
      await _pay(groups, group.id, 'user-ana');
      await _pay(groups, group.id, 'user-bia');

      final leave = await groups.leave(group.id, userId: 'user-ana');
      expect(leave, isA<LeaveGroupFailure>());
      expect(
        (leave as LeaveGroupFailure).reason,
        LeaveGroupFailureReason.creatorMustDelete,
      );

      final deleted = await groups.deleteGroup(group.id, userId: 'user-ana');
      expect(deleted, isA<DeleteGroupSuccess>());
      final cancelled = (deleted as DeleteGroupSuccess).group;
      expect(cancelled.isCancelled, isTrue);
      expect(cancelled.filledSpots, 0);
      for (final person in cancelled.participants) {
        if (person.payment == PaymentStatus.released) {
          expect(person.refundReason, RefundReason.holdReleased);
          continue;
        }
        expect(person.refund, RefundStatus.refunded);
        expect(person.refundReason, RefundReason.organizerCancelledEvent);
      }

      final listed = await groups.listByCity(SampleIds.portoAlegre);
      expect(listed.map((item) => item.id), isNot(contains(group.id)));
      final mine = await groups.listForUser('user-bia');
      expect(mine.map((item) => item.id), contains(group.id));

      final again = await groups.deleteGroup(group.id, userId: 'user-ana');
      expect(
        (again as DeleteGroupFailure).reason,
        DeleteGroupFailureReason.alreadyCancelled,
      );
    },
  );

  test('a started session cannot be deleted or lose a participant', () async {
    final created = await groups.create(
      _request(
        extraSpots: 2,
        creatorUserId: 'user-ana',
        creatorDisplayName: 'Ana',
      ),
    );
    final group = (created as CreateGroupSuccess).group;
    final guest = await groups.join(
      group.id,
      participantUserId: 'user-bia',
      participantName: 'Bia',
      markAsLocalUser: false,
    );
    final memberId = (guest as JoinSuccess).group.participants
        .firstWhere((person) => person.userId == 'user-bia')
        .id;
    _shift(database, group.id, sampleNow.subtract(const Duration(minutes: 10)));

    final removed = await groups.removeMember(
      group.id,
      actorUserId: 'user-ana',
      memberId: memberId,
    );
    expect(
      (removed as RemoveMemberFailure).reason,
      RemoveMemberFailureReason.sessionStarted,
    );
    expect(
      GroupMessages.removeFailure(RemoveMemberFailureReason.sessionStarted),
      'A sessão já começou.',
    );

    final deleted = await groups.deleteGroup(group.id, userId: 'user-ana');
    expect(
      (deleted as DeleteGroupFailure).reason,
      DeleteGroupFailureReason.sessionStarted,
    );
    final still = await groups.getById(group.id);
    expect(still!.isCancelled, isFalse);
    expect(still.participantForUser('user-bia')!.occupiesSeat, isTrue);
    expect(still.filledSpots, 0);

    _shift(database, group.id, sampleNow.subtract(const Duration(hours: 3)));
    final ended = await groups.deleteGroup(group.id, userId: 'user-ana');
    expect(
      (ended as DeleteGroupFailure).reason,
      DeleteGroupFailureReason.sessionEnded,
    );
  });

  test('a non-creator cannot delete a group', () async {
    final result = await groups.deleteGroup(
      SampleIds.groupSpCoberturaOpen,
      userId: 'user-local',
    );
    expect(result, isA<DeleteGroupFailure>());
    expect(
      (result as DeleteGroupFailure).reason,
      DeleteGroupFailureReason.notCreator,
    );
    final listed = await groups.listByCity('florianopolis');
    expect(
      listed.map((group) => group.id),
      contains(SampleIds.groupSpCoberturaOpen),
    );
  });

  test('removing a participant refunds them and frees the seat', () async {
    final created = await groups.create(
      _request(
        extraSpots: 2,
        creatorUserId: 'user-ana',
        creatorDisplayName: 'Ana',
      ),
    );
    final group = (created as CreateGroupSuccess).group;
    await _pay(groups, group.id, 'user-ana');
    final guest = await groups.join(
      group.id,
      participantUserId: 'user-bia',
      participantName: 'Bia',
      markAsLocalUser: false,
    );
    final memberId = (guest as JoinSuccess).group.participants
        .firstWhere((person) => person.userId == 'user-bia')
        .id;
    await _pay(groups, group.id, 'user-bia');

    final removed = await groups.removeMember(
      group.id,
      actorUserId: 'user-ana',
      memberId: memberId,
    );
    final updated = (removed as RemoveMemberSuccess).group;
    final bia = updated.participantForUser('user-bia')!;
    expect(bia.refundReason, RefundReason.holdReleased);
    expect(updated.filledSpots, 1);

    final replacement = await groups.join(
      group.id,
      participantUserId: 'user-caio',
      participantName: 'Caio',
      markAsLocalUser: false,
    );
    expect(replacement, isA<JoinSuccess>());
    expect((replacement as JoinSuccess).group.filledSpots, 1);
    await _pay(groups, group.id, 'user-caio');
    expect((await groups.getById(group.id))!.filledSpots, 2);
  });

  test('the same person cannot sit in two overlapping groups', () async {
    _shift(
      database,
      SampleIds.groupSpMetroAlmost,
      sampleNow.add(const Duration(hours: 5)),
    );
    _shift(
      database,
      SampleIds.groupSpCoberturaOpen,
      sampleNow.add(const Duration(hours: 5, minutes: 30)),
    );

    final first = await groups.join(
      SampleIds.groupSpMetroAlmost,
      participantUserId: 'user-local',
      participantName: 'Você',
    );
    expect(first, isA<JoinSuccess>());
    final second = await groups.join(
      SampleIds.groupSpCoberturaOpen,
      participantUserId: 'user-local',
      participantName: 'Você',
    );
    expect(second, isA<JoinFailure>());
    expect(
      (second as JoinFailure).reason,
      JoinFailureReason.overlapsAnotherGroup,
    );
    final cobertura = await groups.getById(SampleIds.groupSpCoberturaOpen);
    expect(cobertura!.joinedByMe, isFalse);
  });

  test('a group that already started cannot be joined or created', () async {
    _shift(
      database,
      SampleIds.groupSpCoberturaOpen,
      sampleNow.subtract(const Duration(minutes: 10)),
    );
    final join = await groups.join(
      SampleIds.groupSpCoberturaOpen,
      participantUserId: 'user-local',
      participantName: 'Você',
    );
    expect((join as JoinFailure).reason, JoinFailureReason.alreadyStarted);

    final pastSlot = database.slots.firstWhere(
      (slot) => slot.id == SampleIds.slotSpMetroPast,
    );
    expect(pastSlot.startsAt.isBefore(sampleNow), isTrue);
    final created = await groups.create(
      CreateGroupRequest(
        cityId: 'florianopolis',
        houseId: SampleIds.houseSpAugusta,
        roomId: SampleIds.roomSpMetro,
        slotId: pastSlot.id,
        extraSpots: 2,
        creatorUserId: 'user-local',
        creatorDisplayName: 'Você',
      ),
    );
    expect(
      (created as CreateGroupFailure).reason,
      CreateGroupFailureReason.alreadyStarted,
    );
  });

  test(
    'an ended group leaves the city list and stays on the member history',
    () async {
      final joined = await groups.join(
        SampleIds.groupSpCoberturaOpen,
        participantUserId: 'user-local',
        participantName: 'Você',
      );
      expect(joined, isA<JoinSuccess>());
      final current = database.groups.firstWhere(
        (group) => group.id == SampleIds.groupSpCoberturaOpen,
      );
      _shift(
        database,
        current.id,
        sampleNow.subtract(Duration(minutes: current.durationMinutes + 5)),
      );

      final listed = await groups.listByCity('florianopolis');
      expect(
        listed.map((group) => group.id),
        isNot(contains(SampleIds.groupSpCoberturaOpen)),
      );
      final mine = await groups.listForUser('user-local');
      expect(
        mine.map((group) => group.id),
        contains(SampleIds.groupSpCoberturaOpen),
      );
      final again = await groups.join(
        SampleIds.groupSpCoberturaOpen,
        participantUserId: 'user-local',
        participantName: 'Você',
      );
      expect((again as JoinFailure).reason, JoinFailureReason.sessionEnded);
    },
  );

  test(
    'paying confirms the seat and confirming without pay does not',
    () async {
      final joined = await groups.join(
        SampleIds.groupSpCoberturaOpen,
        participantUserId: 'user-local',
        participantName: 'Você',
      );
      final before = (joined as JoinSuccess).group.confirmedCount;
      final blocked = await groups.confirmAttendance(
        SampleIds.groupSpCoberturaOpen,
        userId: 'user-local',
      );
      expect(
        (blocked as ConfirmAttendanceFailure).reason,
        ConfirmAttendanceFailureReason.paymentRequired,
      );
      final paid = await groups.payShare(
        SampleIds.groupSpCoberturaOpen,
        userId: 'user-local',
        kind: PaymentMethodKind.pix,
      );
      final group = (paid as PayShareSuccess).group;
      expect(group.participantForUser('user-local')!.isConfirmed, isTrue);
      expect(group.confirmedCount, before + 1);
      expect(group.filledSpots, joined.group.filledSpots + 1);
    },
  );

  test('the second payment of the last seat is refunded', () async {
    final index = database.groups.indexWhere(
      (group) => group.id == SampleIds.groupSpCoberturaOpen,
    );
    final current = database.groups[index];
    database.groups[index] = current.copyWith(
      totalSpots: current.filledSpots + 1,
    );
    final first = await groups.join(
      SampleIds.groupSpCoberturaOpen,
      participantUserId: 'user-local',
      participantName: 'Você',
    );
    final second = await groups.join(
      SampleIds.groupSpCoberturaOpen,
      participantUserId: 'user-other',
      participantName: 'Outro',
      markAsLocalUser: false,
    );
    expect(first, isA<JoinSuccess>());
    expect(second, isA<JoinSuccess>());
    expect((second as JoinSuccess).group.filledSpots, current.filledSpots);
    final winner = await groups.payShare(
      SampleIds.groupSpCoberturaOpen,
      userId: 'user-local',
      kind: PaymentMethodKind.pix,
    );
    expect(winner, isA<PayShareSuccess>());
    final loserPay = await groups.payShare(
      SampleIds.groupSpCoberturaOpen,
      userId: 'user-other',
      kind: PaymentMethodKind.pix,
    );
    expect(
      (loserPay as PayShareFailure).reason,
      PayShareFailureReason.unavailable,
    );
    final loser = database.groups[index].participantForUser('user-other');
    expect(loser!.attendance, AttendanceStatus.cancelled);
    expect(loser.refund, RefundStatus.refundPending);
    expect(loser.refundReason, RefundReason.groupDidNotClose);
    expect(database.groups[index].filledSpots, current.filledSpots + 1);
  });

  test('the creator can edit the size and the note inside the room', () async {
    final created = await groups.create(
      _request(
        extraSpots: 2,
        creatorUserId: 'user-ana',
        creatorDisplayName: 'Ana',
      ),
    );
    final group = (created as CreateGroupSuccess).group;
    final tooSmall = await groups.edit(
      group.id,
      actorUserId: 'user-ana',
      totalSpots: 1,
      note: 'oi',
    );
    expect(
      (tooSmall as EditGroupFailure).reason,
      EditGroupFailureReason.belowMinimum,
    );

    final saved = await groups.edit(
      group.id,
      actorUserId: 'user-ana',
      totalSpots: group.roomCapacity,
      note: '  Levar documento  ',
    );
    final updated = (saved as EditGroupSuccess).group;
    expect(updated.totalSpots, group.roomCapacity);
    expect(updated.note, 'Levar documento');
  });

  test('edit uses the same occupied count as the group', () async {
    final created = await groups.create(
      _request(
        extraSpots: 2,
        creatorUserId: 'user-ana',
        creatorDisplayName: 'Ana',
      ),
    );
    final group = (created as CreateGroupSuccess).group;
    await groups.join(
      group.id,
      participantUserId: 'user-bia',
      participantName: 'Bia',
      markAsLocalUser: false,
    );
    final index = database.groups.indexWhere((item) => item.id == group.id);
    final seated = database.groups[index];
    expect(seated.seatedCount, 2);
    database.groups[index] = seated.copyWith(filledSpots: 1);
    expect(database.groups[index].occupiedSpots, 2);

    final tooSmall = await groups.edit(
      group.id,
      actorUserId: 'user-ana',
      totalSpots: 1,
      note: '',
    );
    expect(
      (tooSmall as EditGroupFailure).reason,
      EditGroupFailureReason.belowOccupancy,
    );

    database.groups[index] = database.groups[index].copyWith(filledSpots: 4);
    expect(database.groups[index].occupiedSpots, 4);
    final belowStored = await groups.edit(
      group.id,
      actorUserId: 'user-ana',
      totalSpots: 3,
      note: '',
    );
    expect(
      (belowStored as EditGroupFailure).reason,
      EditGroupFailureReason.belowOccupancy,
    );
  });

  test(
    'an unpaid seat is released at the close deadline without a refund',
    () async {
      final created = await groups.create(
        _request(
          extraSpots: 2,
          creatorUserId: 'user-ana',
          creatorDisplayName: 'Ana',
        ),
      );
      final group = (created as CreateGroupSuccess).group;
      expect(group.participants.single.payment, PaymentStatus.pending);

      clock.instant = group.closesAt!.add(const Duration(minutes: 1));
      final after = await groups.getById(group.id);
      final ana = after!.participantForUser('user-ana')!;
      expect(ana.occupiesSeat, isFalse);
      expect(ana.refund, RefundStatus.none);
      expect(after.isCancelled, isTrue);
    },
  );
}

Future<void> _expectRefund(
  FakeGroupRepository groups,
  FakeDatabase database,
  DateTime startsAt,
  RefundStatus status,
  RefundReason reason,
) async {
  final id = SampleIds.groupSpCoberturaOpen;
  _shift(database, id, startsAt);
  final index = database.groups.indexWhere((group) => group.id == id);
  final current = database.groups[index];
  database.groups[index] = current.copyWith(
    participants: current.participants
        .where((person) => person.userId != 'user-local')
        .toList(),
    filledSpots: current.participants
        .where((person) => person.userId != 'user-local' && person.occupiesSeat)
        .length,
  );
  final joined = await groups.join(
    id,
    participantUserId: 'user-local',
    participantName: 'Você',
  );
  expect(joined, isA<JoinSuccess>(), reason: '$startsAt');
  final seated = (joined as JoinSuccess).group.participantForUser('user-local');
  expect(seated, isNotNull, reason: startsAt.toString());
  final stored = database.groups
      .firstWhere((group) => group.id == id)
      .participantForUser('user-local');
  expect(
    stored?.occupiesSeat,
    isTrue,
    reason: 'stored ${stored?.userId} at $startsAt',
  );
  await _pay(groups, id, 'user-local');
  final left = await groups.leave(id, userId: 'user-local');
  final me = (left as LeaveGroupSuccess).group.participantForUser(
    'user-local',
  )!;
  expect(me.refund, status);
  expect(me.refundReason, reason);
}

Future<void> _pay(
  FakeGroupRepository groups,
  String groupId,
  String userId,
) async {
  final result = await groups.payShare(
    groupId,
    userId: userId,
    kind: PaymentMethodKind.pix,
  );
  if (result is PayShareFailure) {
    fail(result.reason.name);
  }
  expect(result, isA<PayShareSuccess>());
}

void _shift(FakeDatabase database, String id, DateTime startsAt) {
  final index = database.groups.indexWhere((group) => group.id == id);
  database.groups[index] = database.groups[index].copyWith(startsAt: startsAt);
}

CreateGroupRequest _request({
  required int extraSpots,
  required String creatorUserId,
  required String creatorDisplayName,
}) {
  return CreateGroupRequest(
    cityId: 'santa-maria',
    houseId: SampleIds.housePoaRedencao,
    roomId: SampleIds.roomPoaEstufa,
    slotId: SampleIds.slotPoaEstufaFree,
    extraSpots: extraSpots,
    creatorUserId: creatorUserId,
    creatorDisplayName: creatorDisplayName,
  );
}
