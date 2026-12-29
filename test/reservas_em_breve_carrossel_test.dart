import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/data/fake_database.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/providers/repositories.dart';

import 'support/pump_app.dart';
import 'support/sample_clock.dart';

const _puzzleId = 'cwb-puzzle';
const _hackerId = 'room-cwb-hacker';
const _acertoId = 'room-cwb-acerto';
const _soonIds = [_acertoId, _hackerId];

void main() {
  testWidgets(
    'em 390 as salas em breve ficam lado a lado e o arrasto revela a próxima',
    (tester) async {
      await _pumpHome(tester, viewport: const Size(390, 844));
      await _revealSoon(tester);

      expect(find.byKey(const Key('rooms-soon-title')), findsOneWidget);
      expect(find.text(reservasEmBreveLabel), findsWidgets);

      final first = find.byKey(AppKeys.roomCard(_soonIds[0]));
      final second = find.byKey(AppKeys.roomCard(_soonIds[1]));
      expect(first, findsOneWidget);
      expect(second, findsOneWidget);
      expect(
        tester.getTopLeft(first).dy,
        closeTo(tester.getTopLeft(second).dy, 1),
      );

      final scrollable = _soonScrollable();
      expect(scrollable, findsOneWidget);
      expect(tester.widget<Scrollable>(scrollable).axis, Axis.horizontal);

      final before = tester.getTopLeft(second).dx;
      await tester.drag(scrollable, const Offset(-240, 0));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(second).dx, lessThan(before - 40));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('uma sala em breve sozinha não estoura a faixa', (tester) async {
    await _pumpHome(
      tester,
      viewport: const Size(390, 844),
      database: _puzzleClosed(keepRooms: {_hackerId}),
    );
    await _revealSoon(tester);

    expect(find.byKey(AppKeys.roomCard(_hackerId)), findsOneWidget);
    expect(find.byKey(AppKeys.roomCard(_acertoId)), findsNothing);
    expect(find.byKey(AppKeys.carouselNext('rooms-soon')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('salas abertas e em breve usam carrosséis com ids diferentes', (
    tester,
  ) async {
    await _pumpHome(tester, viewport: const Size(390, 844));
    await tester.scrollUntilVisible(
      find.byKey(AppKeys.roomsCarousel),
      400,
      scrollable: verticalScrollable,
    );
    await tester.pumpAndSettle();

    expect(find.byKey(AppKeys.carouselFrame('rooms')), findsOneWidget);
    expect(find.byKey(AppKeys.carouselFrame('rooms-soon')), findsOneWidget);
    expect(find.byKey(AppKeys.carouselItem('rooms', 0)), findsOneWidget);
    expect(find.byKey(AppKeys.carouselItem('rooms-soon', 0)), findsOneWidget);
    expect(find.byKey(AppKeys.carouselNext('rooms')), findsOneWidget);
    expect(find.byKey(AppKeys.carouselNext('rooms-soon')), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(AppKeys.carouselFrame('rooms')),
      200,
      scrollable: verticalScrollable,
    );
    expect(find.byKey(AppKeys.carouselFrame('rooms')), findsOneWidget);
    await _revealSoon(tester);
    expect(find.byKey(AppKeys.roomCard(_hackerId)), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const Key('rooms-soon-title'))).dy,
      greaterThan(tester.getTopLeft(find.text('Salas')).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('em 1280 as salas em breve continuam no carrossel', (
    tester,
  ) async {
    await _pumpHome(tester, viewport: const Size(1280, 900));
    await _revealSoon(tester);

    final first = find.byKey(AppKeys.roomCard(_soonIds[0]));
    final second = find.byKey(AppKeys.roomCard(_soonIds[1]));
    expect(
      tester.getTopLeft(first).dy,
      closeTo(tester.getTopLeft(second).dy, 1),
    );
    expect(_soonScrollable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a busca e o tipo de jogo continuam filtrando as salas em breve',
    (tester) async {
      await _pumpHome(tester, viewport: const Size(390, 844));
      await tester.enterText(find.byKey(AppKeys.groupSearch), 'Hacker');
      await tester.pumpAndSettle();
      await _revealSoon(tester);

      expect(find.byKey(AppKeys.roomCard(_hackerId)), findsOneWidget);
      expect(find.byKey(AppKeys.roomCard(_acertoId)), findsNothing);
      expect(find.byKey(const Key('rooms-soon-title')), findsOneWidget);

      await tester.enterText(find.byKey(AppKeys.groupSearch), '');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(AppKeys.gameTypeSelector),
        -400,
        scrollable: verticalScrollable,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(AppKeys.gameTypeSelector));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(AppKeys.gameTypeOption('escape-room')));
      await tester.pumpAndSettle();
      await _revealSoon(tester);
      expect(find.byKey(AppKeys.roomCard(_hackerId)), findsOneWidget);
    },
  );

  for (final width in const [360.0, 390.0, 1280.0]) {
    testWidgets(
      'Reservas em breve não estoura em ${width.toInt()} px com fonte 1,3x',
      (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _pumpHome(tester, viewport: Size(width, 900));
        await _revealSoon(tester);
        expect(find.byKey(const Key('rooms-soon-title')), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.scrollUntilVisible(
          find.byKey(AppKeys.otherHousesSection),
          400,
          scrollable: verticalScrollable,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }
}

Future<void> _pumpHome(
  WidgetTester tester, {
  required Size viewport,
  FakeDatabase? database,
}) async {
  await pumpScapeMatch(
    tester,
    viewport: viewport,
    overrides: [
      clockProvider.overrideWithValue(FixedClock(sampleNow)),
      fakeDatabaseProvider.overrideWithValue(database ?? _puzzleClosed()),
    ],
  );
}

Future<void> _revealSoon(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.byKey(const Key('rooms-soon-title')),
    400,
    scrollable: verticalScrollable,
  );
  await tester.pumpAndSettle();
}

Finder _soonScrollable() {
  return find.ancestor(
    of: find.byKey(AppKeys.roomCard(_soonIds[0])),
    matching: find.byWidgetPredicate(
      (widget) => widget is Scrollable && widget.axis == Axis.horizontal,
    ),
  );
}

FakeDatabase _puzzleClosed({Set<String>? keepRooms}) {
  final base = loadSampleDatabase();
  final rooms = [
    for (final room in base.rooms)
      if (room.houseId != _puzzleId ||
          keepRooms == null ||
          keepRooms.contains(room.id))
        room,
  ];
  final roomIds = rooms.map((room) => room.id).toSet();
  return FakeDatabase(
    cities: base.cities,
    houses: [
      for (final house in base.houses)
        house.id == _puzzleId
            ? house.copyWith(receivesPayments: false, financeReady: false)
            : house,
    ],
    rooms: rooms,
    slots: [
      for (final slot in base.slots)
        if (roomIds.contains(slot.roomId)) slot,
    ],
    groups: [
      for (final group in base.groups)
        if (roomIds.contains(group.roomId)) group,
    ],
  );
}
