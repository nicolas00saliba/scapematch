import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/groups/domain/group_rules.dart';
import 'package:scapematch/features/groups/presentation/create_group_screen.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';
import 'package:scapematch/features/groups/presentation/invite_screen.dart';
import 'package:scapematch/providers/repositories.dart';

import 'support/pump_app.dart';
import 'support/sample_clock.dart';

void main() {
  test('grupo fica aberto até o horário de início da sessão', () {
    final now = DateTime(2026, 10, 27, 12);
    final startsAt = now.add(const Duration(hours: 48));
    expect(
      GroupRules.closeDeadline(startsAt: startsAt, now: now),
      startsAt,
    );
    expect(
      GroupRules.missedMinimum(
        alreadyCancelled: false,
        portalOwned: false,
        filledSpots: 2,
        minimumSpots: 3,
        closesAt: startsAt,
        startsAt: startsAt,
        now: startsAt,
      ),
      isTrue,
    );
  });

  test('cancelledBanner diferencia prazo e organizador', () {
    expect(
      GroupMessages.cancelledBannerFor(GroupMessages.missedCloseReason),
      GroupMessages.missedCloseBanner,
    );
    expect(
      GroupMessages.cancelledBannerFor('organizer'),
      GroupMessages.cancelledBanner,
    );
    expect(GroupMessages.cancelledBannerFor(''), GroupMessages.cancelledBanner);
    expect(
      GroupMessages.cancelledBannerFor('Cancelada pela casa'),
      GroupMessages.cancelledOtherBanner,
    );
    expect(
      GroupMessages.missedCloseBanner,
      'O grupo não atingiu o mínimo até o prazo e foi cancelado. Quem pagou recebe reembolso integral.',
    );
  });

  testWidgets('convite aberto mostra o prazo para confirmar', (tester) async {
    await pumpScapeMatch(
      tester,
      overrides: [clockProvider.overrideWithValue(FixedClock(sampleNow))],
    );
    GoRouter.of(tester.element(find.byType(Scaffold).first))
        .go('/convite/${SampleIds.groupSpCoberturaOpen}');
    await tester.pumpAndSettle();
    expect(find.byType(InviteScreen), findsOneWidget);
    expect(find.byKey(AppKeys.closeDeadline), findsOneWidget);
    expect(find.textContaining('Prazo para confirmar'), findsOneWidget);
    expect(find.text(GroupMessages.closeDeadlineHint), findsOneWidget);
  });

  testWidgets('convite cancelado por prazo não culpa o organizador', (
    tester,
  ) async {
    await pumpScapeMatch(
      tester,
      overrides: [clockProvider.overrideWithValue(FixedClock(sampleNow))],
    );
    GoRouter.of(tester.element(find.byType(Scaffold).first))
        .go('/convite/grp-cwb-cofre-missed');
    await tester.pumpAndSettle();
    expect(find.text(GroupMessages.missedCloseBanner), findsOneWidget);
    expect(find.text(GroupMessages.cancelledBanner), findsNothing);
  });

  testWidgets('criar grupo avisa quando o mínimo passa o da sala', (
    tester,
  ) async {
    await pumpScapeMatch(tester);
    final create = find.byKey(AppKeys.roomCreateGroup(SampleIds.roomCwbCofre));
    await revealCarouselItem(tester, 'rooms', create);
    await tester.tap(create);
    await tester.pumpAndSettle();
    expect(find.byType(CreateGroupScreen), findsOneWidget);
    expect(find.byKey(AppKeys.minimumAboveRoom), findsNothing);

    await tester.ensureVisible(find.byKey(AppKeys.minimumPlayersIncrement));
    await tester.tap(find.byKey(AppKeys.minimumPlayersIncrement));
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.minimumAboveRoom), findsOneWidget);
    expect(
      find.text(
        GroupMessages.minimumAboveRoom(chosen: 3, roomMinimum: 2),
      ),
      findsOneWidget,
    );
  });
}
