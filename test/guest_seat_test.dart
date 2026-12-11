import 'dart:typed_data';

import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/data/sample_data.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/groups/data/fake_group_repository.dart';
import 'package:scapematch/features/groups/data/guest_photo_picker.dart';
import 'package:scapematch/features/groups/domain/attendance.dart';
import 'package:scapematch/features/groups/domain/group_outcomes.dart';
import 'package:scapematch/features/groups/domain/group_rules.dart';
import 'package:scapematch/features/groups/domain/guest_photo.dart';
import 'package:scapematch/features/groups/presentation/group_detail_screen.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';
import 'package:scapematch/providers/repositories.dart';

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

  test('foto aceita jpeg png e webp até 2 MB', () {
    expect(
      guestPhotoFromBytes(Uint8List.fromList([0xff, 0xd8, 0xff, 0x00]))
          ?.contentType,
      'image/jpeg',
    );
    expect(
      guestPhotoFromBytes(
        Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
      )?.extension,
      'png',
    );
    expect(guestPhotoFromBytes(Uint8List.fromList([1, 2, 3, 4])), isNull);
    expect(guestPhotoFromBytes(Uint8List(guestPhotoMaxBytes + 1)), isNull);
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
    final png = _png();
    await pumpScapeMatch(
      tester,
      overrides: [
        clockProvider.overrideWithValue(FixedClock(now)),
        fakeDatabaseProvider.overrideWithValue(database),
        guestPhotoPickerProvider.overrideWithValue(_FixedPhoto(png)),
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
    await tester.tap(find.byKey(AppKeys.guestPhoto));
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.guestFace('draft')), findsOneWidget);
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
    expect(paid.avatarBytes, png);
  });
}

FakeGroupRepository _groups() {
  return FakeGroupRepository(
    buildSampleDatabase(now: sampleNow),
    clock: FixedClock(sampleNow),
    latency: Duration.zero,
  );
}

Uint8List _png() {
  return Uint8List.fromList(const [
    0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, //
    0x00, 0x00, 0x00, 0x0d, 0x49, 0x48, 0x44, 0x52, //
    0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, //
    0x08, 0x06, 0x00, 0x00, 0x00, 0x1f, 0x15, 0xc4, //
    0x89, 0x00, 0x00, 0x00, 0x0a, 0x49, 0x44, 0x41, //
    0x54, 0x78, 0x9c, 0x63, 0x00, 0x01, 0x00, 0x00, //
    0x05, 0x00, 0x01, 0x0d, 0x0a, 0x2d, 0xb4, 0x00, //
    0x00, 0x00, 0x00, 0x49, 0x45, 0x4e, 0x44, 0xae, //
    0x42, 0x60, 0x82,
  ]);
}

class _FixedPhoto implements GuestPhotoPicker {
  const _FixedPhoto(this.bytes);

  final Uint8List bytes;

  @override
  Future<GuestPhoto?> pick() async => guestPhotoFromBytes(bytes);
}
