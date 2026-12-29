import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/app/retry.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/core/mode/app_mode.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/min_tap_target.dart';
import 'package:scapematch/features/account/domain/current_user.dart';
import 'package:scapematch/features/auth/data/fake_auth_repository.dart';
import 'package:scapematch/features/auth/presentation/complete_signup_screen.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/catalog/presentation/popular_rooms_section.dart';
import 'package:scapematch/features/catalog/presentation/room_carousels_section.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/domain/one_seat_call.dart';
import 'package:scapematch/features/groups/domain/participant.dart';
import 'package:scapematch/features/groups/presentation/group_card.dart';
import 'package:scapematch/features/groups/presentation/home_grid_slots.dart';
import 'package:scapematch/features/groups/presentation/my_group_card.dart';
import 'package:scapematch/features/onboarding/data/onboarding_store.dart';
import 'package:scapematch/features/onboarding/presentation/onboarding_controller.dart';
import 'package:scapematch/providers/repositories.dart';

import 'support/fixed_groups.dart';
import 'support/pump_app.dart';
import 'support/sample_clock.dart';

Size hitArea(WidgetTester tester, Finder finder) {
  final box = tester.renderObject<RenderBox>(finder);
  final origin = box.localToGlobal(Offset.zero);
  final center = origin + Offset(box.size.width / 2, box.size.height / 2);

  bool hits(Offset global) {
    final result = tester.hitTestOnBinding(global);
    for (final entry in result.path) {
      final target = entry.target;
      if (identical(target, box)) return true;
      if (target is RenderObject) {
        RenderObject? node = target;
        while (node != null) {
          if (identical(node, box)) return true;
          node = node.parent;
        }
      }
    }
    return false;
  }

  double edge(Offset dir) {
    var distance = 0.0;
    const step = 0.5;
    const limit = 220.0;
    while (distance + step <= limit && hits(center + dir * (distance + step))) {
      distance += step;
    }
    return distance;
  }

  return Size(
    edge(const Offset(-1, 0)) + edge(const Offset(1, 0)) + 0.5,
    edge(const Offset(0, -1)) + edge(const Offset(0, 1)) + 0.5,
  );
}

Rect globalHitRect(WidgetTester tester, Finder control) {
  final target = tester.renderObject<RenderMinTapTarget>(
    find.ancestor(of: control, matching: find.byType(MinTapTarget)),
  );
  final local = target.hitRect;
  final topLeft = target.localToGlobal(local.topLeft);
  final bottomRight = target.localToGlobal(local.bottomRight);
  return Rect.fromPoints(topLeft, bottomRight);
}

Future<void> tapEdges(WidgetTester tester, Rect rect) async {
  final inset = 1.0;
  await tester.tapAt(Offset(rect.center.dx, rect.top + inset));
  await tester.tapAt(Offset(rect.center.dx, rect.bottom - inset));
  await tester.tapAt(Offset(rect.left + inset, rect.center.dy));
  await tester.tapAt(Offset(rect.right - inset, rect.center.dy));
  await tester.pump();
}

void main() {
  testWidgets('Convidar denso chega a 48 de altura sem crescer o desenho', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final group = curitibaSampleGroups().firstWhere(
      (item) => item.id == SampleIds.groupCwbCofreAlmost,
    );
    var invites = 0;
    var cards = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Brightness.light),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: 280,
              child: GroupCard(
                group: group,
                now: sampleNow,
                dense: true,
                onTap: () => cards++,
                onInvite: () => invites++,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final invite = find.byKey(AppKeys.inviteOnCard(group.id));
    final visual = tester.getSize(invite);
    expect(visual.height, lessThan(48));
    expect(tester.getSize(find.byKey(AppKeys.groupCard(group.id))).height, 125);
    final hit = hitArea(tester, invite);
    expect(hit.height, greaterThanOrEqualTo(48));
    expect(hit.width, greaterThanOrEqualTo(48));

    await tapEdges(tester, globalHitRect(tester, invite));
    expect(invites, 4);
    expect(cards, 0);

    await tester.tapAt(
      tester.getCenter(find.byKey(AppKeys.groupCard(group.id))) -
          const Offset(80, 0),
    );
    await tester.pump();
    expect(cards, 1);
  });

  testWidgets('slot da grade e Meus grupos chegam a 48', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Brightness.light),
        home: const Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: 280,
              child: HomeGridSlotCard(kind: HomeGridSlotKind.createGroup),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final criar = find.widgetWithText(TextButton, 'Criar');
    expect(tester.getSize(criar).height, lessThan(48));
    expect(hitArea(tester, criar).height, greaterThanOrEqualTo(48));
    expect(tester.getSize(find.byType(HomeGridSlotCard)).height, 108);

    final group = curitibaSampleGroups().firstWhere(
      (item) => item.id == SampleIds.groupCwbCofreAlmost,
    );
    var invites = 0;
    var reviews = 0;
    var cards = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Brightness.light),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: 360,
              child: MyGroupCard(
                group: group,
                member: group.participants.isEmpty
                    ? null
                    : group.participants.first,
                onTap: () => cards++,
                onInvite: () => invites++,
                onHouse: () {},
                onReview: () => reviews++,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final myInvite = find.byKey(AppKeys.inviteOnCard(group.id));
    final myReview = find.byKey(AppKeys.reviewInvite(group.id));
    expect(tester.getSize(myInvite).height, lessThan(48));
    expect(hitArea(tester, myInvite).height, greaterThanOrEqualTo(48));
    expect(hitArea(tester, myReview).height, greaterThanOrEqualTo(48));

    final inviteHit = globalHitRect(tester, myInvite);
    final reviewHit = globalHitRect(tester, myReview);
    expect(inviteHit.right, lessThanOrEqualTo(reviewHit.left + 0.5));

    await tapEdges(tester, inviteHit);
    expect(invites, 4);
    expect(reviews, 0);
    await tapEdges(tester, reviewHit);
    expect(reviews, 4);
    expect(cards, 0);
  });

  testWidgets('Home em 390x844: Convidar e última vaga com 48 de toque', (
    tester,
  ) async {
    await pumpScapeMatch(
      tester,
      viewport: const Size(390, 844),
      overrides: [clockProvider.overrideWithValue(loadSampleClock())],
    );
    final windowScroll = find.descendant(
      of: find.byKey(AppKeys.groupWindow),
      matching: find.byWidgetPredicate(
        (widget) => widget is Scrollable && widget.axis == Axis.vertical,
      ),
    );

    final invite = find.byKey(
      AppKeys.inviteOnCard(SampleIds.groupCwbCofreAlmost),
    );
    await tester.ensureVisible(invite);
    await tester.pumpAndSettle();
    await tester.drag(windowScroll, const Offset(0, 80));
    await tester.pumpAndSettle();
    expect(tester.getSize(invite).height, lessThan(48));
    final inviteHit = hitArea(tester, invite);
    expect(inviteHit.height, greaterThanOrEqualTo(48));
    expect(inviteHit.width, greaterThanOrEqualTo(48));

    final join = find.byWidgetPredicate(
      (widget) =>
          widget.key is ValueKey<String> &&
          (widget.key! as ValueKey<String>).value.startsWith('one-seat-join-'),
    );
    expect(join, findsWidgets);
    await tester.ensureVisible(join.first);
    await tester.pumpAndSettle();
    await tester.drag(windowScroll, const Offset(0, 40));
    await tester.pumpAndSettle();
    expect(tester.getSize(join.first).height, 44);
    final joinHit = hitArea(tester, join.first);
    expect(joinHit.height, greaterThanOrEqualTo(48));
    expect(joinHit.width, greaterThanOrEqualTo(48));
  });

  testWidgets('caixa dos termos chega a 48 e o texto ao lado não marca', (
    tester,
  ) async {
    await pumpScapeMatch(tester, viewport: const Size(390, 844));
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/cadastro');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(AppKeys.signupTerms));
    await tester.pumpAndSettle();

    final box = find.byKey(AppKeys.signupTerms);
    expect(tester.getSize(box), const Size(32, 32));
    expect(hitArea(tester, box), const Size(48, 48));
    expect(tester.widget<Checkbox>(box).value, isFalse);
    await tester.tap(find.textContaining('Li e aceito os'));
    await tester.pumpAndSettle();
    expect(tester.widget<Checkbox>(box).value, isFalse);

    final rect = globalHitRect(tester, box);
    await tester.tapAt(rect.topLeft + const Offset(1, 1));
    await tester.pumpAndSettle();
    expect(tester.widget<Checkbox>(box).value, isTrue);
  });

  testWidgets('caixa do cadastro Google chega a 48', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final auth = FakeAuthRepository(
      signedIn: const CurrentUser(
        id: 'google-1',
        displayName: 'Ana',
        googleProfilePending: true,
      ),
    );
    final router = GoRouter(
      initialLocation: '/cadastro/completar',
      routes: [
        GoRoute(
          path: '/cadastro/completar',
          builder: (context, state) => const CompleteSignupScreen(),
        ),
        GoRoute(
          path: '/legal/:document',
          builder: (context, state) => const SizedBox.shrink(),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        retry: noAutomaticRetry,
        overrides: [
          clockProvider.overrideWithValue(
            FixedClock(DateTime(2026, 11, 4, 15)),
          ),
          authRepositoryProvider.overrideWithValue(auth),
        ],
        child: MaterialApp.router(
          theme: buildAppTheme(Brightness.light),
          locale: const Locale('pt', 'BR'),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(AppKeys.signupTerms));
    await tester.pumpAndSettle();
    final box = find.byKey(AppKeys.signupTerms);
    expect(tester.getSize(box), const Size(32, 32));
    expect(hitArea(tester, box).height, greaterThanOrEqualTo(48));
    expect(hitArea(tester, box).width, greaterThanOrEqualTo(48));
    await tester.tap(find.textContaining('Li e aceito os'));
    await tester.pumpAndSettle();
    expect(tester.widget<Checkbox>(box).value, isFalse);
  });

  testWidgets('Ver tudo continua com 32 de toque', (tester) async {
    await pumpScapeMatch(
      tester,
      viewport: const Size(390, 844),
      overrides: [clockProvider.overrideWithValue(loadSampleClock())],
    );
    await tester.ensureVisible(find.byKey(AppKeys.newsSeeAll));
    await tester.pumpAndSettle();
    final see = tester.getRect(find.byKey(AppKeys.newsSeeAll));
    final feed = tester.getRect(find.byKey(AppKeys.newsFeed));
    expect(see.top, closeTo(feed.top, 0.5));
    expect(
      hitArea(tester, find.byKey(AppKeys.newsSeeAll)).height,
      lessThan(48),
    );

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      ProviderScope(
        retry: noAutomaticRetry,
        overrides: [
          onboardingModeProvider.overrideWithValue(AppMode.demo),
          onboardingStoreProvider.overrideWithValue(
            OnboardingStore(seen: true),
          ),
          clockProvider.overrideWithValue(loadSampleClock()),
        ],
        child: MaterialApp(
          theme: buildAppTheme(Brightness.light),
          home: const Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  PopularRoomsSection(),
                  RoomThemeSpan(start: 0, count: 1),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.popularSeeAll), findsOneWidget);
    expect(
      hitArea(tester, find.byKey(AppKeys.popularSeeAll)).height,
      lessThan(48),
    );
    final roomSeeAll = find.byWidgetPredicate(
      (widget) =>
          widget.key is ValueKey<String> &&
          (widget.key! as ValueKey<String>).value.startsWith('room-see-all-'),
    );
    expect(hitArea(tester, roomSeeAll.first).height, lessThan(48));
  });

  testWidgets('selo da última vaga passa de 4,5:1 sem crescer o cartão', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final group = _oneSeat();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Brightness.light),
        home: Scaffold(
          body: GroupCard(
            group: group,
            now: DateTime(2026, 12, 18, 18, 30),
            onTap: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final badge = find.byKey(Key('one-seat-badge-${group.id}'));
    final text = tester.widget<Text>(badge);
    final box = tester.widget<DecoratedBox>(
      find.ancestor(of: badge, matching: find.byType(DecoratedBox)).first,
    );
    final background = (box.decoration as BoxDecoration).color!;
    final ink = text.style!.color!;
    expect(background, const Color(0xFFF08A4B));
    expect(ink, const Color(0xFF161513));
    expect(_contrast(ink, background), greaterThanOrEqualTo(4.5));
    expect(find.text(OneSeatCall.badge), findsOneWidget);
    expect(
      tester.getSize(find.byKey(Key('one-seat-join-${group.id}'))).height,
      44,
    );
  });
}

Group _oneSeat() {
  return Group(
    id: 'g-one-seat',
    cityId: 'c',
    cityName: 'Curitiba',
    houseId: 'h',
    houseName: 'Ninja',
    neighborhood: 'Centro',
    roomId: 'r',
    roomName: 'O Cofre',
    roomTheme: 'Mistério',
    roomCapacity: 8,
    durationMinutes: 60,
    difficulty: Difficulty.medium,
    slotId: 's',
    startsAt: DateTime(2026, 12, 20, 19),
    filledSpots: 3,
    totalSpots: 6,
    participants: [
      for (var i = 0; i < 3; i++)
        Participant(
          id: 'p$i',
          displayName: 'Pessoa $i',
          isCreator: i == 0,
          isLocalUser: false,
        ),
    ],
    priceCents: 9000,
    minimumSpots: 4,
    closesAt: DateTime(2026, 12, 19, 12),
    coverAsset: 'assets/images/rooms/aventura.jpg',
  );
}

double _contrast(Color foreground, Color background) {
  final lighter = math.max(_luminance(foreground), _luminance(background));
  final darker = math.min(_luminance(foreground), _luminance(background));
  return (lighter + 0.05) / (darker + 0.05);
}

double _luminance(Color color) {
  double channel(double value) {
    return value <= 0.04045
        ? value / 12.92
        : math.pow((value + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * channel(color.r) +
      0.7152 * channel(color.g) +
      0.0722 * channel(color.b);
}
