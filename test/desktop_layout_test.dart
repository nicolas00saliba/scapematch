import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/core/geo/geo_point.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/scape_logo.dart';
import 'package:scapematch/core/ui/person_avatar.dart';
import 'package:scapematch/core/ui/scape_photo.dart';
import 'package:scapematch/features/groups/presentation/group_card.dart';
import 'package:scapematch/features/home/presentation/home_screen.dart';
import 'package:scapematch/features/map/data/user_location.dart';
import 'package:scapematch/features/map/presentation/map_tiles.dart';
import 'package:scapematch/providers/repositories.dart';

import 'support/memory_tiles.dart';
import 'support/pump_app.dart';

void main() {
  testWidgets('the phone keeps the bottom bar and the group window', (
    tester,
  ) async {
    await pumpScapeMatch(
      tester,
      overrides: [
        mapTileProvider.overrideWithValue(MemoryTileProvider()),
        userLocationSourceProvider.overrideWithValue(
          FixedUserLocation.device(cityCenters[SampleIds.curitiba]!),
        ),
      ],
    );

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byKey(AppKeys.groupWindow), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is ScapeLogo &&
            widget.variant == ScapeLogoVariant.mark &&
            widget.height == 28,
      ),
      findsOneWidget,
    );
    expect(
      tester.getSize(find.byKey(AppKeys.groupSearch)).width,
      lessThan(520),
    );

    GoRouter.of(tester.element(find.byType(Scaffold).first))
        .go('/sala/${SampleIds.roomCwbCofre}');
    await tester.pumpAndSettle();

    final title = tester.getTopLeft(find.text('Missão Ninja'));
    final action = tester.getTopLeft(
      find.byKey(AppKeys.roomFindGroup(SampleIds.roomCwbCofre)),
    );
    expect(action.dy, greaterThan(title.dy + 40));
  });

  testWidgets('desktop opens a site with a top nav, a grid and a side column', (
    tester,
  ) async {
    await pumpScapeMatch(
      tester,
      overrides: [
        mapTileProvider.overrideWithValue(MemoryTileProvider()),
        userLocationSourceProvider.overrideWithValue(
          FixedUserLocation.device(cityCenters[SampleIds.curitiba]!),
        ),
      ],
    );
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is ScapeLogo && widget.variant == ScapeLogoVariant.full,
      ),
      findsOneWidget,
    );
    expect(tester.getTopLeft(find.byKey(AppKeys.homeTab)).dy, lessThan(72));
    expect(
      tester.getCenter(find.byKey(AppKeys.homeTab)).dx,
      lessThan(tester.getCenter(find.byKey(AppKeys.nearTab)).dx),
    );
    expect(find.byKey(AppKeys.groupWindow), findsNothing);
    expect(
      tester.getSize(find.byKey(AppKeys.groupSearch)).width,
      greaterThan(700),
    );

    final cards = find.descendant(
      of: find.byType(HomeScreen),
      matching: find.byWidgetPredicate((widget) {
        final key = widget.key;
        return key is ValueKey<String> && key.value.startsWith('group-card-');
      }),
    );
    expect(cards, findsWidgets);
    final first = tester.getRect(cards.at(0));
    final second = tester.getRect(cards.at(1));
    expect((first.top - second.top).abs(), lessThan(2));
    expect((first.left - second.left).abs(), greaterThan(200));

    GoRouter.of(tester.element(find.byType(Scaffold).first))
        .go('/sala/${SampleIds.roomCwbCofre}');
    await tester.pumpAndSettle();

    final title = tester.getTopLeft(find.text('Missão Ninja'));
    final action = tester.getTopLeft(
      find.byKey(AppKeys.roomFindGroup(SampleIds.roomCwbCofre)),
    );
    expect(action.dx, greaterThan(title.dx + 200));

    await tester.tap(find.byKey(AppKeys.nearTab));
    await tester.pumpAndSettle();

    final sheet = tester.getRect(find.byKey(AppKeys.mapSheet));
    final map = tester.getRect(find.byType(FlutterMap));
    expect(sheet.right, lessThanOrEqualTo(map.left + 1));
    expect(map.right, closeTo(1280, 2));
  });

  testWidgets('desktop news is one card and keeps moving forward', (
    tester,
  ) async {
    await pumpScapeMatch(tester);
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(AppKeys.carouselFrame('news')),
      500,
      scrollable: verticalScrollable,
    );
    await tester.pumpAndSettle();

    expect(find.byKey(AppKeys.carouselPrevious('news')), findsNothing);
    final next = find.byKey(AppKeys.carouselNext('news'));
    expect(next, findsOneWidget);
    final frame = tester.getRect(find.byKey(AppKeys.carouselFrame('news')));
    final first = tester.getRect(find.byKey(AppKeys.carouselItem('news', 0)));
    expect(first.width, closeTo(frame.width, 2));
    expect(first.left, closeTo(frame.left, 2));

    await tester.ensureVisible(next);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.carouselPrevious('news')), findsOneWidget);

    for (var step = 0; step < 16; step++) {
      final forward = find.byKey(AppKeys.carouselNext('news'));
      expect(forward, findsOneWidget, reason: 'passo $step');
      await tester.ensureVisible(forward);
      await tester.tap(forward);
      await tester.pumpAndSettle();
    }
    expect(find.byKey(AppKeys.carouselNext('news')), findsOneWidget);
    final newsScroll = tester.state<ScrollableState>(
      find.descendant(
        of: find.byKey(AppKeys.carouselFrame('news')),
        matching: find.byWidgetPredicate(
          (widget) => widget is Scrollable && widget.axis == Axis.horizontal,
        ),
      ),
    );
    if (newsScroll.position.pixels <= 1) {
      final forward = find.byKey(AppKeys.carouselNext('news'));
      await tester.ensureVisible(forward);
      await tester.tap(forward);
      await tester.pumpAndSettle();
    }
    expect(find.byKey(AppKeys.carouselPrevious('news')), findsOneWidget);
  });

  testWidgets('desktop home cards are shorter and the phone card stays wide', (
    tester,
  ) async {
    await pumpScapeMatch(tester);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    await tester.pumpAndSettle();

    final phoneCard = find.byKey(
      AppKeys.groupCard(SampleIds.groupCwbCofreAlmost),
    );
    final phoneCover = tester.getSize(
      find.descendant(of: phoneCard, matching: find.byType(ScapePhoto)).first,
    );
    final phoneHeight = tester.getSize(phoneCard).height;
    expect(phoneCover.width, closeTo(groupCardCoverWidth, 1));
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Convidar'), findsWidgets);
    expect(find.textContaining('para confirmar'), findsWidgets);
    expect(
      find.descendant(of: phoneCard, matching: find.textContaining('mín.')),
      findsWidgets,
    );
    expect(
      find.descendant(of: phoneCard, matching: find.byType(UserAvatar)),
      findsWidgets,
    );

    tester.view.physicalSize = const Size(1280, 900);
    await tester.pumpAndSettle();

    final webCard = find.byKey(
      AppKeys.groupCard(SampleIds.groupCwbCofreAlmost),
    );
    final webCover = tester.getSize(
      find.descendant(of: webCard, matching: find.byType(ScapePhoto)).first,
    );
    final webHeight = tester.getSize(webCard).height;
    expect(find.byType(NavigationBar), findsNothing);
    expect(webCover.width, closeTo(groupCardDenseCoverWidth, 1));
    expect(webHeight, lessThan(phoneHeight - 24));
    expect(
      find.descendant(of: webCard, matching: find.text('Convidar')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: webCard, matching: find.textContaining('Confirmado')),
      findsWidgets,
    );
    expect(
      find.descendant(of: webCard, matching: find.textContaining('mín.')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: webCard, matching: find.textContaining('Host quer')),
      findsNothing,
    );
    expect(
      find.descendant(of: webCard, matching: find.byType(UserAvatar)),
      findsNothing,
    );
    expect(
      find.descendant(of: webCard, matching: find.text('Quase cheio')),
      findsNothing,
    );

    final promos = tester.getTopLeft(find.byKey(AppKeys.promoCarousel)).dy;
    final news = tester.getTopLeft(find.byKey(AppKeys.newsFeed)).dy;
    final searchBottom = tester
        .getBottomLeft(find.byKey(AppKeys.groupSearch))
        .dy;
    expect((promos - news).abs(), lessThan(8));
    expect(promos, greaterThan(searchBottom));
    expect(tester.getTopLeft(webCard).dy, greaterThan(news));
  });

  testWidgets(
    'desktop home shows promos, news and the first row without scrolling',
    (tester) async {
      // A grade de exemplo usa 14:00, 16:30, 19:00 e 21:00. Quando falta
      // menos de 1 h para as 21:00, a sessão "em breve" vai para o dia
      // seguinte e um grupo a uma vaga entra na primeira fileira. No dia
      // seguinte, às 13:10, ele continua nela, com o selo de amigo.
      final beforeJump = DateTime(2026, 12, 18, 18, 30);
      final afterJump = DateTime(2026, 12, 18, 20, 45);
      final nextAfternoon = DateTime(2026, 12, 19, 13, 10);
      for (final now in [beforeJump, afterJump, nextAfternoon]) {
        await pumpScapeMatch(
          tester,
          overrides: [clockProvider.overrideWithValue(FixedClock(now))],
        );
        for (final size in const [Size(1280, 720), Size(1440, 900)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          await tester.pumpAndSettle();
          _expectWebHomeAboveTheFold(tester, size);
          if (size.height == 720 && now == afterJump) {
            final porao = find.byKey(AppKeys.groupCard('grp-cwb-porao-quase'));
            expect(
              find.descendant(
                of: porao,
                matching: find.byKey(const Key('one-seat-grp-cwb-porao-quase')),
              ),
              findsOneWidget,
              reason: '$now',
            );
            expect(
              (tester.getTopLeft(porao).dy -
                      tester.getTopLeft(_homeGroupCards().at(0)).dy)
                  .abs(),
              lessThan(2),
              reason: 'o grupo a uma vaga fica na primeira fileira às $now',
            );
          }
          if (size.height == 720 && now == nextAfternoon) {
            expect(
              find.byKey(const Key('one-seat-grp-curitiba-near-2')),
              findsOneWidget,
              reason: '$now',
            );
          }
        }
      }
    },
  );
}

Finder _homeGroupCards() {
  return find.descendant(
    of: find.byType(HomeScreen),
    matching: find.byWidgetPredicate((widget) {
      final key = widget.key;
      return key is ValueKey<String> && key.value.startsWith('group-card-');
    }),
  );
}

void _expectWebHomeAboveTheFold(WidgetTester tester, Size size) {
  final scroll = tester.state<ScrollableState>(verticalScrollable).position;
  expect(scroll.pixels, 0, reason: '$size');
  final viewportTop = tester.getTopLeft(verticalScrollable).dy;
  final viewportBottom = viewportTop + scroll.viewportDimension;

  final searchBottom = tester.getBottomLeft(find.byKey(AppKeys.groupSearch)).dy;
  final promos = tester.getRect(find.byKey(AppKeys.promoCarousel));
  final news = tester.getRect(find.byKey(AppKeys.newsFeed));
  expect(promos.top, greaterThan(searchBottom), reason: '$size');
  expect((promos.top - news.top).abs(), lessThan(8), reason: '$size');
  expect(news.bottom, lessThanOrEqualTo(viewportBottom), reason: '$size');
  expect(find.byKey(AppKeys.carouselNext('news')), findsOneWidget);
  expect(
    tester.getBottomLeft(find.byKey(AppKeys.carouselNext('news'))).dy,
    lessThanOrEqualTo(viewportBottom + 1),
    reason: '$size',
  );

  final cards = _homeGroupCards();
  expect(cards, findsAtLeastNWidgets(4));
  final firstTop = tester.getTopLeft(cards.at(0)).dy;
  final firstBottom = tester.getBottomLeft(cards.at(0)).dy;
  final highlightsBottom = promos.bottom > news.bottom
      ? promos.bottom
      : news.bottom;
  expect(firstTop, greaterThan(highlightsBottom - 1));
  expect(
    firstBottom,
    lessThanOrEqualTo(viewportBottom + 1),
    reason:
        '$size cardBottom=$firstBottom viewport=$viewportBottom '
        'promo=${promos.height} news=${news.height}',
  );
  for (var index = 1; index < 4; index++) {
    expect(
      (tester.getTopLeft(cards.at(index)).dy - firstTop).abs(),
      lessThan(2),
      reason: '$size coluna $index',
    );
    expect(
      tester.getBottomLeft(cards.at(index)).dy,
      lessThanOrEqualTo(viewportBottom + 1),
      reason: '$size coluna $index',
    );
  }
  expect(
    tester.getTopLeft(cards.at(4)).dy,
    greaterThan(firstBottom - 1),
    reason: '$size',
  );
}
