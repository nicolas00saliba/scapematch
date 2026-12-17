import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/data/sample_data.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/media_placeholder.dart';
import 'package:scapematch/features/groups/data/fake_group_repository.dart';
import 'package:scapematch/features/groups/domain/attendance.dart';
import 'package:scapematch/features/groups/domain/group_outcomes.dart';
import 'package:scapematch/features/groups/domain/group_rules.dart';
import 'package:scapematch/features/groups/presentation/add_guest_sheet.dart';
import 'package:scapematch/features/groups/presentation/group_detail_screen.dart';
import 'package:scapematch/features/groups/presentation/group_dialogs.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';
import 'package:scapematch/providers/repositories.dart';

import 'support/choose_pix.dart';
import 'support/pump_app.dart';
import 'support/sample_clock.dart';

const _groupId = 'grp-curitiba-near-1';

void main() {
  test('nome do convidado ignora espaço sobrando e recusa vazio', () {
    expect(GroupRules.guestName('  Ana   Silva '), 'Ana Silva');
    expect(GroupRules.guestName('   '), isNull);
    expect(GroupRules.guestName('Ana\nSilva'), 'Ana Silva');
    expect(GroupRules.guestName('Ana\u0007'), isNull);
    expect(GroupRules.guestName('a' * 81), isNull);
  });

  testWidgets('a folha do convidado pede só o nome', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showAddGuestSheet(context),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    expect(find.text(GroupMessages.addGuestTitle), findsOneWidget);
    expect(find.text(GroupMessages.addGuestHelp), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AddGuestSheet),
        matching: find.textContaining('foto'),
      ),
      findsNothing,
    );
    expect(find.byKey(AppKeys.guestName), findsOneWidget);
    expect(find.byKey(AppKeys.guestSubmit), findsOneWidget);
  });

  test('convidado aparece, a vaga entra no split e o limite segura', () async {
    final groups = _groups();
    await groups.join(
      _groupId,
      participantUserId: 'user-local',
      participantName: 'Nícolas',
    );
    final added = await groups.addGuest(
      _groupId,
      actorUserId: 'user-local',
      name: '  Prima   Luna ',
    );
    expect(added, isA<AddGuestSuccess>());
    final seated = (added as AddGuestSuccess).group;
    final guest = seated.participants.last;
    expect(guest.displayName, 'Prima Luna');
    expect(guest.isGuest, isTrue);
    expect(guest.userId, isNull);
    expect(guest.invitedBy, 'user-local');
    expect(guest.occupiesSeat, isTrue);

    final stranger = await groups.addGuest(
      _groupId,
      actorUserId: 'user-bia',
      name: 'Outra',
    );
    expect(
      (stranger as AddGuestFailure).reason,
      AddGuestFailureReason.notMember,
    );

    final mine = await groups.payShare(
      _groupId,
      userId: 'user-local',
      kind: PaymentMethodKind.pix,
    );
    expect(mine, isA<PayShareSuccess>());
    final theirs = await groups.payShare(
      _groupId,
      userId: 'user-local',
      kind: PaymentMethodKind.pix,
      memberId: guest.id,
    );
    expect(theirs, isA<PayShareSuccess>());

    final paid = (theirs as PayShareSuccess).group;
    final paidGuest = paid.participants.last;
    expect(paidGuest.payment, PaymentStatus.reserved);
    expect(paid.filledSpots, greaterThan(seated.filledSpots));

    final book = groups.payments.lookup(_groupId)!;
    final hostShare = book.shares.firstWhere(
      (share) => share.playerId == 'user-local',
    );
    final guestShare = book.shares.firstWhere(
      (share) => share.playerId == guest.id,
    );
    expect(guestShare.amountCents, paid.priceCents);
    expect(guestShare.amountCents, hostShare.amountCents);
    expect(guestShare.commissionCents, hostShare.commissionCents);
    expect(guestShare.netCents, hostShare.netCents);
    expect(
      guestShare.commissionCents,
      commissionCents(guestShare.amountCents, book.commissionBps),
    );

    final database = buildSampleDatabase(now: sampleNow);
    final tight = FakeGroupRepository(
      database,
      clock: FixedClock(sampleNow),
      latency: Duration.zero,
    );
    final index = database.groups.indexWhere((group) => group.id == _groupId);
    database.groups[index] = database.groups[index].copyWith(totalSpots: 2);
    await tight.join(
      _groupId,
      participantUserId: 'user-local',
      participantName: 'Nícolas',
    );
    final first = await tight.addGuest(
      _groupId,
      actorUserId: 'user-local',
      name: 'Primo',
    );
    expect(first, isA<AddGuestSuccess>());
    final second = await tight.addGuest(
      _groupId,
      actorUserId: 'user-local',
      name: 'Prima',
    );
    expect((second as AddGuestFailure).reason, AddGuestFailureReason.full);
  });

  testWidgets('integrante adiciona o convidado e paga a vaga', (tester) async {
    final now = sampleNow;
    final database = buildSampleDatabase(now: now);
    await pumpScapeMatch(
      tester,
      overrides: [
        clockProvider.overrideWithValue(FixedClock(now)),
        fakeDatabaseProvider.overrideWithValue(database),
      ],
    );

    await tester.enterText(find.byKey(AppKeys.groupSearch), 'Missão');
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(AppKeys.groupCard(SampleIds.groupCwbCofreAlmost)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(GroupDetailScreen), findsOneWidget);
    await tester.tap(find.byKey(AppKeys.joinButton));
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.addGuest), findsOneWidget);

    await tester.tap(find.byKey(AppKeys.addGuest));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(AddGuestSheet),
        matching: find.textContaining('foto'),
      ),
      findsNothing,
    );
    expect(find.byKey(AppKeys.guestName), findsOneWidget);
    await tester.enterText(find.byKey(AppKeys.guestName), 'Prima Luna');
    await tester.tap(find.byKey(AppKeys.guestSubmit));
    await tester.pumpAndSettle();

    expect(find.text('Prima Luna'), findsWidgets);
    expect(find.textContaining('Convidado'), findsWidgets);
    expect(find.text('Pagar vaga'), findsOneWidget);
    final guest = database.groups
        .firstWhere((group) => group.id == SampleIds.groupCwbCofreAlmost)
        .participants
        .firstWhere((person) => person.isGuest);
    final pay = find.byKey(AppKeys.payGuest(guest.id));
    final scrollable = find.descendant(
      of: find.byType(GroupDetailScreen),
      matching: find.byWidgetPredicate(
        (widget) => widget is Scrollable && widget.axis == Axis.vertical,
      ),
    );
    await tester.scrollUntilVisible(pay, 200, scrollable: scrollable.first);
    for (var step = 0; step < 6; step++) {
      final rect = tester.getRect(pay);
      if (rect.top > 80 && rect.bottom < 1400) break;
      await tester.drag(
        scrollable.first,
        Offset(0, rect.bottom > 1400 ? -350 : 200),
      );
      await tester.pumpAndSettle();
    }
    await tester.tap(pay);
    await tester.pumpAndSettle();
    expect(
      find.text(GroupMessages.payGuestTitle('Prima Luna')),
      findsOneWidget,
    );
    await choosePixIfUnset(tester);
    final simulate = find.byKey(AppKeys.paySimulate);
    await tester.scrollUntilVisible(
      simulate,
      200,
      scrollable: find
          .descendant(
            of: find.byKey(AppKeys.paySheet),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(simulate);
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.payConfirmed), findsOneWidget);

    final paid = database.groups
        .firstWhere((group) => group.id == SampleIds.groupCwbCofreAlmost)
        .participants
        .firstWhere((person) => person.isGuest);
    expect(paid.displayName, 'Prima Luna');
    expect(paid.payment, PaymentStatus.paid);
    expect(
      find.descendant(
        of: find.byKey(AppKeys.guestFace(paid.id)),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is MediaPlaceholder &&
              widget.kind == MediaPlaceholderKind.person,
        ),
      ),
      findsOneWidget,
    );
  });

  test('cancelar um convidado não mexe no participante nem no outro', () async {
    final now = sampleNow;
    final database = buildSampleDatabase(now: now);
    final index = database.groups.indexWhere((group) => group.id == _groupId);
    database.groups[index] = database.groups[index].copyWith(
      totalSpots: 8,
      minimumSpots: 2,
      confirmedAt: now,
    );
    final groups = FakeGroupRepository(
      database,
      clock: FixedClock(now),
      latency: Duration.zero,
    );
    await groups.join(
      _groupId,
      participantUserId: 'user-local',
      participantName: 'Nícolas',
    );
    await groups.join(
      _groupId,
      participantUserId: 'user-bia',
      participantName: 'Bia',
      markAsLocalUser: false,
    );
    expect(
      await groups.payShare(
        _groupId,
        userId: 'user-local',
        kind: PaymentMethodKind.pix,
      ),
      isA<PayShareSuccess>(),
    );
    final first = await groups.addGuest(
      _groupId,
      actorUserId: 'user-local',
      name: 'Prima',
    );
    final second = await groups.addGuest(
      _groupId,
      actorUserId: 'user-local',
      name: 'Sol',
    );
    final prima = (first as AddGuestSuccess).group.participants.firstWhere(
      (person) => person.displayName == 'Prima',
    );
    final sol = (second as AddGuestSuccess).group.participants.firstWhere(
      (person) => person.displayName == 'Sol',
    );
    expect(
      await groups.payShare(
        _groupId,
        userId: 'user-local',
        kind: PaymentMethodKind.pix,
        memberId: prima.id,
      ),
      isA<PayShareSuccess>(),
    );
    expect(
      await groups.payShare(
        _groupId,
        userId: 'user-local',
        kind: PaymentMethodKind.pix,
        memberId: sol.id,
      ),
      isA<PayShareSuccess>(),
    );
    final price = database.groups[index].priceCents;
    expect(
      await groups.previewGuestRefund(
        _groupId,
        userId: 'user-local',
        memberId: prima.id,
      ),
      price - 199,
    );
    expect(
      await groups.previewGuestRefund(
        _groupId,
        userId: 'user-bia',
        memberId: prima.id,
      ),
      isNull,
    );

    final filledBefore = database.groups[index].filledSpots;
    final blocked = await groups.removeGuest(
      _groupId,
      actorUserId: 'user-bia',
      memberId: prima.id,
    );
    expect(blocked, isA<RemoveMemberFailure>());

    final removed = await groups.removeGuest(
      _groupId,
      actorUserId: 'user-local',
      memberId: prima.id,
    );
    expect(removed, isA<RemoveMemberSuccess>());
    final after = (removed as RemoveMemberSuccess).group;
    final host = after.participants.firstWhere(
      (person) => person.userId == 'user-local',
    );
    final other = after.participants.firstWhere(
      (person) => person.id == sol.id,
    );
    final gone = after.participants.firstWhere(
      (person) => person.id == prima.id,
    );
    expect(host.occupiesSeat, isTrue);
    expect(host.payment, PaymentStatus.paid);
    expect(other.occupiesSeat, isTrue);
    expect(other.payment, PaymentStatus.paid);
    expect(gone.occupiesSeat, isFalse);
    expect(gone.refund, RefundStatus.refunded);
    expect(gone.refundReason, RefundReason.organizerRemovedMember);
    expect(after.filledSpots, lessThan(filledBefore));

    final again = await groups.removeGuest(
      _groupId,
      actorUserId: 'user-local',
      memberId: prima.id,
    );
    expect(again, isA<RemoveMemberFailure>());
    expect(
      database.groups[index].participants
          .firstWhere((person) => person.userId == 'user-local')
          .payment,
      PaymentStatus.paid,
    );

    final house = await groups.cancelGuestForHouse(
      _groupId,
      houseId: after.houseId,
      memberId: sol.id,
    );
    expect(house, isA<RemoveMemberSuccess>());
    final left = (house as RemoveMemberSuccess).group;
    expect(
      left.participants
          .firstWhere((person) => person.userId == 'user-local')
          .payment,
      PaymentStatus.paid,
    );
    expect(
      left.participants
          .firstWhere((person) => person.id == sol.id)
          .occupiesSeat,
      isFalse,
    );
  });

  testWidgets('o aviso mostra o valor da vaga do convidado', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showCancelGuestDialog(
                context,
                name: 'Prima',
                paid: true,
                refunds: true,
                refundCents: 7801,
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.text(GroupMessages.guestCancelTitle('Prima')), findsOneWidget);
    expect(
      find.text(GroupMessages.guestCancelRefund('Prima', 7801)),
      findsOneWidget,
    );
    expect(find.text(GroupMessages.cancelGuestRefund), findsOneWidget);
  });
}

FakeGroupRepository _groups() {
  return FakeGroupRepository(
    buildSampleDatabase(now: sampleNow),
    clock: FixedClock(sampleNow),
    latency: Duration.zero,
  );
}
