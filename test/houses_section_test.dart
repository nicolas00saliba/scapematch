import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/retry.dart';
import 'package:scapematch/app/scapematch_app.dart';
import 'package:scapematch/core/data/fake_database.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/media_placeholder.dart';
import 'package:scapematch/features/catalog/data/catalog_repository.dart';
import 'package:scapematch/features/catalog/data/fake_catalog_repository.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/features/catalog/domain/house_listing.dart';
import 'package:scapematch/features/catalog/domain/open_slot.dart';
import 'package:scapematch/features/catalog/domain/room_listing.dart';
import 'package:scapematch/features/catalog/domain/time_slot.dart';
import 'package:scapematch/features/catalog/domain/unclaimed_house.dart';
import 'package:scapematch/features/groups/data/selected_game_type_store.dart';
import 'package:scapematch/features/groups/domain/game_type.dart';
import 'package:scapematch/features/groups/presentation/selected_game_type_controller.dart';
import 'package:scapematch/features/onboarding/data/onboarding_store.dart';
import 'package:scapematch/features/onboarding/presentation/onboarding_controller.dart';
import 'package:scapematch/providers/repositories.dart';

import 'support/house_without_rooms.dart';
import 'support/pump_app.dart';
import 'support/sample_clock.dart';

void main() {
  testWidgets('Casas sits between Novidades and Salas in the light theme', (
    tester,
  ) async {
    await pumpScapeMatch(
      tester,
      overrides: [clockProvider.overrideWithValue(FixedClock(sampleNow))],
    );

    double top(Key key) => tester.getTopLeft(find.byKey(key)).dy;
    expect(top(AppKeys.newsFeed), lessThan(top(AppKeys.housesSection)));
    expect(top(AppKeys.housesSection), lessThan(top(AppKeys.roomsCarousel)));
    expect(
      find.descendant(
        of: find.byKey(AppKeys.housesSection),
        matching: find.text('Ver tudo'),
      ),
      findsNothing,
    );
    expect(
      Theme.of(tester.element(find.byKey(AppKeys.housesSection))).brightness,
      Brightness.light,
    );

    final ninja = find.byKey(AppKeys.houseCard(SampleIds.houseCwbRuaXv));
    await revealCarouselItem(tester, 'houses', ninja);
    expect(
      find.descendant(of: ninja, matching: find.text('Curitiba · Rebouças')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: ninja, matching: find.text('3 salas')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: ninja,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Image &&
              widget.semanticLabel == 'Logo da Ninja Escape Room',
        ),
      ),
      findsOneWidget,
    );

    final puzzle = find.byKey(AppKeys.houseCard('cwb-puzzle'));
    await revealCarouselItem(tester, 'houses', puzzle);
    expect(
      find.descendant(
        of: puzzle,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is ColoredBox && widget.color == const Color(0xFF0E1716),
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a house with no rooms opens its profile', (tester) async {
    await pumpScapeMatch(
      tester,
      overrides: [
        clockProvider.overrideWithValue(FixedClock(sampleNow)),
        fakeDatabaseProvider.overrideWithValue(databaseWithHouseWithoutRooms()),
        selectedGameTypeStoreProvider.overrideWithValue(
          SelectedGameTypeStore(savedGameTypeId: GameTypes.escapeRoom),
        ),
      ],
    );

    final card = find.byKey(AppKeys.houseCard(houseWithoutRoomsId));
    await revealCarouselItem(tester, 'houses', card);
    expect(
      find.descendant(of: card, matching: find.text('Ateliê Portão')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.text('Curitiba')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.text('Sem salas ainda')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: card,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is MediaPlaceholder &&
              widget.kind == MediaPlaceholderKind.house,
        ),
      ),
      findsOneWidget,
    );

    final handle = tester.ensureSemantics();
    expect(
      tester.getSemantics(card),
      isSemantics(
        label: 'Ateliê Portão. Curitiba. Sem salas ainda.',
        isButton: true,
      ),
    );
    handle.dispose();

    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.houseProfile), findsOneWidget);
    expect(find.text('Esta casa ainda não publicou salas.'), findsOneWidget);
  });

  testWidgets('houses follow the selected city', (tester) async {
    await pumpScapeMatch(
      tester,
      overrides: [clockProvider.overrideWithValue(FixedClock(sampleNow))],
    );

    await _selectCity(tester, 'florianopolis');
    await revealCarouselItem(
      tester,
      'houses',
      find.byKey(AppKeys.houseCard(SampleIds.houseSpAugusta)),
    );
    expect(
      find.byKey(AppKeys.houseCard(SampleIds.houseCwbRuaXv)),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byKey(AppKeys.houseCard(SampleIds.houseSpAugusta)),
        matching: find.text('Florianópolis · Trindade'),
      ),
      findsOneWidget,
    );

    await _selectCity(tester, SampleIds.portoAlegre);
    await tester.scrollUntilVisible(
      find.byKey(AppKeys.housesSection),
      400,
      scrollable: verticalScrollable,
    );
    expect(
      find.text('Ainda não há casas de exemplo nesta cidade.'),
      findsOneWidget,
    );
    expect(
      find.byKey(AppKeys.houseCard(SampleIds.houseCwbRuaXv)),
      findsNothing,
    );
  });

  testWidgets('a long house name ellipsizes on a narrow screen', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const longName =
        'Casa de Escape com um nome comprido demais para caber em duas linhas do cartão';
    final database = databaseWithHouseWithoutRooms();
    final longHouse = EscapeHouse(
      id: 'cwb-nome-longo',
      cityId: SampleIds.curitiba,
      name: longName,
      neighborhood: 'Um bairro com nome também comprido demais para a linha',
      latitude: 0,
      longitude: 0,
    );
    await pumpScapeMatch(
      tester,
      viewport: const Size(360, 800),
      overrides: [
        clockProvider.overrideWithValue(FixedClock(sampleNow)),
        fakeDatabaseProvider.overrideWithValue(
          FakeDatabase(
            cities: database.cities,
            houses: [...database.houses, longHouse],
            rooms: database.rooms,
            slots: database.slots,
            groups: database.groups,
          ),
        ),
      ],
    );

    final card = find.byKey(AppKeys.houseCard(longHouse.id));
    await revealCarouselItem(tester, 'houses', card);
    expect(tester.takeException(), isNull);
    final title = tester.widget<Text>(
      find.descendant(of: card, matching: find.text(longName)),
    );
    expect(title.maxLines, 2);
    expect(title.overflow, TextOverflow.ellipsis);
    final place = tester.widget<Text>(
      find.descendant(
        of: card,
        matching: find.text('Curitiba · ${longHouse.neighborhood}'),
      ),
    );
    expect(place.maxLines, 1);
    expect(place.overflow, TextOverflow.ellipsis);
    final width = tester.getSize(find.text(longName)).width;
    final painter = TextPainter(
      text: TextSpan(text: longName, style: title.style),
      textDirection: TextDirection.ltr,
      textScaler: const TextScaler.linear(1.6),
    )..layout(maxWidth: width);
    expect(painter.computeLineMetrics().length, greaterThan(2));
    expect(tester.getSize(card).width, lessThanOrEqualTo(360));
  });

  testWidgets('the houses section shows an error and then retries', (
    tester,
  ) async {
    final gate = _CatalogGate(
      FakeCatalogRepository(loadSampleDatabase(), latency: Duration.zero),
    );
    gate.failListings = true;
    await pumpScapeMatch(
      tester,
      overrides: [
        clockProvider.overrideWithValue(FixedClock(sampleNow)),
        catalogRepositoryProvider.overrideWithValue(gate),
      ],
    );

    await tester.scrollUntilVisible(
      find.byKey(AppKeys.housesRetry),
      400,
      scrollable: verticalScrollable,
    );
    expect(find.text('Não foi possível carregar as casas.'), findsOneWidget);

    gate.failListings = false;
    await tester.tap(find.byKey(AppKeys.housesRetry));
    await tester.pumpAndSettle();
    expect(find.text('Não foi possível carregar as casas.'), findsNothing);
    await revealCarouselItem(
      tester,
      'houses',
      find.byKey(AppKeys.houseCard(SampleIds.houseCwbRuaXv)),
    );
  });

  testWidgets('the houses section shows a loading state', (tester) async {
    final gate = _CatalogGate(
      FakeCatalogRepository(loadSampleDatabase(), latency: Duration.zero),
    );
    gate.pendingListings = Completer<List<HouseListing>>().future;
    tester.view.physicalSize = const Size(400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        retry: noAutomaticRetry,
        overrides: [
          onboardingStoreProvider.overrideWithValue(
            OnboardingStore(seen: true),
          ),
          catalogRepositoryProvider.overrideWithValue(gate),
        ],
        child: const ScapeMatchApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Carregando casas...'), findsOneWidget);
  });
}

Future<void> _selectCity(WidgetTester tester, String cityId) async {
  await tester.ensureVisible(find.byKey(AppKeys.citySelector));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(AppKeys.citySelector));
  await tester.pumpAndSettle();
  await tapCityOption(tester, cityId);
  await tester.pumpAndSettle();
}

/// Só a listagem de casas falha ou espera. O resto do catálogo segue.
class _CatalogGate implements CatalogRepository {
  _CatalogGate(this._inner);

  final CatalogRepository _inner;
  bool failListings = false;
  Future<List<HouseListing>>? pendingListings;

  @override
  Future<List<HouseListing>> listHouseListings(String cityId) {
    final pending = pendingListings;
    if (pending != null) return pending;
    if (failListings) {
      return Future<List<HouseListing>>.error(Exception('casas'));
    }
    return _inner.listHouseListings(cityId);
  }

  @override
  Future<List<EscapeHouse>> listHousesByCity(String cityId) {
    return _inner.listHousesByCity(cityId);
  }

  @override
  Future<List<EscapeRoom>> listRoomsByHouse(String houseId) {
    return _inner.listRoomsByHouse(houseId);
  }

  @override
  Future<List<TimeSlot>> listSlotsByRoom(String roomId) {
    return _inner.listSlotsByRoom(roomId);
  }

  @override
  Future<List<OpenSlot>> listOpenSlots(
    String houseId, {
    required DateTime now,
  }) {
    return _inner.listOpenSlots(houseId, now: now);
  }

  @override
  Future<List<RoomListing>> listRoomsByCity(String cityId) {
    return _inner.listRoomsByCity(cityId);
  }

  @override
  Future<RoomListing?> findRoom(String roomId) => _inner.findRoom(roomId);

  @override
  Future<HouseCatalog?> findHouse(String houseId) => _inner.findHouse(houseId);

  @override
  Future<List<UnclaimedHouse>> listUnclaimedByCity(String cityId) {
    return _inner.listUnclaimedByCity(cityId);
  }

  @override
  Future<UnclaimedHouse?> findUnclaimed(String id) => _inner.findUnclaimed(id);

  @override
  Future<UnclaimedHouse> requestCatalogPlay(String id) {
    return _inner.requestCatalogPlay(id);
  }
}
