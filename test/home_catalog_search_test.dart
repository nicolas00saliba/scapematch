import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/data/fake_database.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/catalog/data/catalog_repository.dart';
import 'package:scapematch/features/catalog/data/fake_catalog_repository.dart';
import 'package:scapematch/features/catalog/domain/catalog_search.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/features/catalog/domain/house_listing.dart';
import 'package:scapematch/features/catalog/domain/open_slot.dart';
import 'package:scapematch/features/catalog/domain/room_listing.dart';
import 'package:scapematch/features/catalog/domain/time_slot.dart';
import 'package:scapematch/features/catalog/domain/unclaimed_house.dart';
import 'package:scapematch/features/catalog/presentation/house_profile_screen.dart';
import 'package:scapematch/features/catalog/presentation/room_detail_screen.dart';
import 'package:scapematch/features/home/presentation/home_screen.dart';
import 'package:scapematch/providers/repositories.dart';

import 'support/pump_app.dart';
import 'support/sample_clock.dart';

void main() {
  test('a busca de casa e sala ignora acento e maiúsculas', () async {
    final catalog = FakeCatalogRepository(
      loadSampleDatabase(),
      latency: Duration.zero,
    );
    final houses = await catalog.listHouseListings(SampleIds.curitiba);
    final rooms = await catalog.listRoomsByCity(SampleIds.curitiba);
    final ninja = houses.singleWhere(
      (listing) => listing.house.id == SampleIds.houseCwbRuaXv,
    );
    final missao = rooms.singleWhere(
      (listing) => listing.room.id == SampleIds.roomCwbCofre,
    );

    expect(houseMatchesQuery(ninja, 'NINJA'), isTrue);
    expect(houseMatchesQuery(ninja, 'ninja'), isTrue);
    expect(roomMatchesQuery(missao, 'missao'), isTrue);
    expect(roomMatchesQuery(missao, 'MISSÃO'), isTrue);
    expect(roomMatchesQuery(missao, 'ninja'), isTrue);
    expect(roomMatchesQuery(missao, 'yakuza'), isFalse);
  });

  testWidgets('busca vazia mantém a Home sem o bloco de resultados', (
    tester,
  ) async {
    await _pumpHome(tester);

    expect(find.byKey(AppKeys.homeSearchResults), findsNothing);
    expect(find.byKey(AppKeys.housesSection), findsOneWidget);
    expect(find.byKey(AppKeys.roomsCarousel), findsOneWidget);
    expect(find.textContaining('Nada encontrado'), findsNothing);
  });

  testWidgets('buscar a casa mostra a casa e as salas dela', (tester) async {
    await _pumpHome(tester);
    await _search(tester, 'Ninja');

    expect(
      find.byKey(AppKeys.houseSearchResult(SampleIds.houseCwbRuaXv)),
      findsOneWidget,
    );
    expect(
      find.byKey(AppKeys.roomSearchResult(SampleIds.roomCwbCofre)),
      findsOneWidget,
    );
    expect(
      find.byKey(AppKeys.roomSearchResult(SampleIds.roomCwbCaldeira)),
      findsOneWidget,
    );
    expect(find.text('Casa'), findsWidgets);
    expect(find.text('Sala'), findsWidgets);
    expect(find.textContaining('Nenhum grupo com'), findsNothing);
    expect(
      find.byKey(AppKeys.groupCard(SampleIds.groupCwbCofreAlmost)),
      findsOneWidget,
    );
  });

  testWidgets('buscar a sala mostra a sala', (tester) async {
    await _pumpHome(tester);
    await _search(tester, 'Missão Ninja');

    expect(
      find.byKey(AppKeys.roomSearchResult(SampleIds.roomCwbCofre)),
      findsOneWidget,
    );
    expect(
      find.byKey(AppKeys.houseSearchResult(SampleIds.houseCwbRuaXv)),
      findsNothing,
    );
    expect(find.text('Missão Ninja'), findsWidgets);
  });

  testWidgets('casa sem grupo aberto continua na busca', (tester) async {
    final sample = loadSampleDatabase();
    final database = FakeDatabase(
      cities: sample.cities,
      houses: sample.houses,
      rooms: sample.rooms,
      slots: sample.slots,
      groups: [
        for (final group in sample.groups)
          if (group.houseId != SampleIds.houseCwbRuaXv) group,
      ],
    );
    await _pumpHome(tester, database: database);
    await _search(tester, 'Ninja');

    expect(
      find.byKey(AppKeys.houseSearchResult(SampleIds.houseCwbRuaXv)),
      findsOneWidget,
    );
    expect(
      find.byKey(AppKeys.roomSearchResult(SampleIds.roomCwbCofre)),
      findsOneWidget,
    );
    expect(
      find.byKey(AppKeys.groupCard(SampleIds.groupCwbCofreAlmost)),
      findsNothing,
    );
    expect(find.textContaining('Nada encontrado'), findsNothing);
    expect(find.textContaining('Nenhum grupo com'), findsNothing);
  });

  testWidgets('acento e maiúsculas diferentes ainda acham a sala', (
    tester,
  ) async {
    await _pumpHome(tester);
    await _search(tester, 'MISSAO');

    expect(
      find.byKey(AppKeys.roomSearchResult(SampleIds.roomCwbCofre)),
      findsOneWidget,
    );
  });

  testWidgets('cidade diferente não mostra a casa de Curitiba', (tester) async {
    await _pumpHome(tester);
    await _selectCity(tester, 'florianopolis');
    await _search(tester, 'Ninja');

    expect(
      find.byKey(AppKeys.houseSearchResult(SampleIds.houseCwbRuaXv)),
      findsNothing,
    );
    expect(
      find.byKey(AppKeys.roomSearchResult(SampleIds.roomCwbCofre)),
      findsNothing,
    );
    expect(find.text('Ninja Escape Room'), findsNothing);
    expect(
      find.text('Nada encontrado com “Ninja” em Florianópolis.'),
      findsOneWidget,
    );
  });

  testWidgets('sem casa, sala nem grupo a mensagem de vazio é coerente', (
    tester,
  ) async {
    await _pumpHome(tester);
    await _search(tester, 'xyzzy-sem-resultado');

    expect(
      find.text('Nada encontrado com “xyzzy-sem-resultado” em Curitiba.'),
      findsOneWidget,
    );
    expect(find.byKey(AppKeys.homeSearchResults), findsNothing);
    expect(find.textContaining('Nenhum grupo com'), findsNothing);
  });

  testWidgets('tocar a casa abre o perfil e tocar a sala abre a sala', (
    tester,
  ) async {
    await _pumpHome(tester);
    await _search(tester, 'Ninja');

    await tester.tap(
      find.byKey(AppKeys.houseSearchResult(SampleIds.houseCwbRuaXv)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(HouseProfileScreen), findsOneWidget);
    expect(find.byKey(AppKeys.houseProfile), findsOneWidget);

    await tester.tap(find.byKey(AppKeys.scapeBack));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);

    await tester.tap(
      find.byKey(AppKeys.roomSearchResult(SampleIds.roomCwbCofre)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(RoomDetailScreen), findsOneWidget);
    expect(find.text('Missão Ninja'), findsWidgets);
  });

  testWidgets('enquanto o catálogo carrega a busca não diz que está vazia', (
    tester,
  ) async {
    final database = loadSampleDatabase();
    final gate = _SearchCatalogGate(
      FakeCatalogRepository(database, latency: Duration.zero),
    );
    final houses = Completer<List<HouseListing>>();
    final rooms = Completer<List<RoomListing>>();
    gate.pendingHouses = houses.future;
    gate.pendingRooms = rooms.future;

    await pumpScapeMatch(
      tester,
      settle: false,
      overrides: [
        clockProvider.overrideWithValue(FixedClock(sampleNow)),
        fakeDatabaseProvider.overrideWithValue(database),
        catalogRepositoryProvider.overrideWithValue(gate),
      ],
    );
    await tester.pump(const Duration(milliseconds: 2800));
    await tester.pump();

    await tester.enterText(find.byKey(AppKeys.groupSearch), 'Ninja');
    await tester.pump();

    expect(find.text('Carregando casas, salas e grupos...'), findsOneWidget);
    expect(find.textContaining('Nada encontrado'), findsNothing);
    expect(find.textContaining('Nenhum grupo com'), findsNothing);

    final catalog = FakeCatalogRepository(database, latency: Duration.zero);
    houses.complete(await catalog.listHouseListings(SampleIds.curitiba));
    rooms.complete(await catalog.listRoomsByCity(SampleIds.curitiba));
    await tester.pumpAndSettle();

    expect(
      find.byKey(AppKeys.houseSearchResult(SampleIds.houseCwbRuaXv)),
      findsOneWidget,
    );
  });

  testWidgets('erro do catálogo não vira mensagem de nenhum resultado', (
    tester,
  ) async {
    final database = loadSampleDatabase();
    final gate = _SearchCatalogGate(
      FakeCatalogRepository(database, latency: Duration.zero),
    )..failCatalog = true;

    await _pumpHome(tester, database: database, catalog: gate);
    await _search(tester, 'Ninja');

    expect(find.text('Não foi possível carregar as casas.'), findsWidgets);
    expect(find.text('Não foi possível carregar as salas.'), findsWidgets);
    expect(find.textContaining('Nada encontrado'), findsNothing);
  });

  testWidgets('a busca cabe no celular estreito e no desktop', (tester) async {
    await _pumpHome(tester, viewport: const Size(360, 800));
    await _search(tester, 'Ninja');
    expect(
      find.byKey(AppKeys.houseSearchResult(SampleIds.houseCwbRuaXv)),
      findsOneWidget,
    );
    final phoneHouse = tester.getRect(
      find.byKey(AppKeys.houseSearchResult(SampleIds.houseCwbRuaXv)),
    );
    expect(phoneHouse.height, greaterThanOrEqualTo(48));
    expect(phoneHouse.width, lessThanOrEqualTo(360));

    await _pumpHome(tester, viewport: const Size(1280, 900));
    await _search(tester, 'Ninja');
    expect(
      find.byKey(AppKeys.houseSearchResult(SampleIds.houseCwbRuaXv)),
      findsOneWidget,
    );
    expect(
      find.byKey(AppKeys.roomSearchResult(SampleIds.roomCwbCofre)),
      findsOneWidget,
    );
    final desktopHouse = tester.getRect(
      find.byKey(AppKeys.houseSearchResult(SampleIds.houseCwbRuaXv)),
    );
    expect(desktopHouse.height, greaterThanOrEqualTo(48));
  });
}

Future<void> _pumpHome(
  WidgetTester tester, {
  FakeDatabase? database,
  CatalogRepository? catalog,
  Size viewport = const Size(400, 1800),
}) async {
  await pumpScapeMatch(
    tester,
    viewport: viewport,
    overrides: [
      clockProvider.overrideWithValue(FixedClock(sampleNow)),
      if (database != null) fakeDatabaseProvider.overrideWithValue(database),
      if (catalog != null) catalogRepositoryProvider.overrideWithValue(catalog),
    ],
  );
}

Future<void> _search(WidgetTester tester, String query) async {
  await tester.enterText(find.byKey(AppKeys.groupSearch), query);
  await tester.pumpAndSettle();
}

Future<void> _selectCity(WidgetTester tester, String cityId) async {
  await tester.ensureVisible(find.byKey(AppKeys.citySelector));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(AppKeys.citySelector));
  await tester.pumpAndSettle();
  await tapCityOption(tester, cityId);
  await tester.pumpAndSettle();
}

class _SearchCatalogGate implements CatalogRepository {
  _SearchCatalogGate(this._inner);

  final CatalogRepository _inner;
  bool failCatalog = false;
  Future<List<HouseListing>>? pendingHouses;
  Future<List<RoomListing>>? pendingRooms;

  @override
  Future<List<HouseListing>> listHouseListings(String cityId) {
    final pending = pendingHouses;
    if (pending != null) return pending;
    if (failCatalog) {
      return Future<List<HouseListing>>.error(Exception('casas'));
    }
    return _inner.listHouseListings(cityId);
  }

  @override
  Future<List<RoomListing>> listRoomsByCity(String cityId) {
    final pending = pendingRooms;
    if (pending != null) return pending;
    if (failCatalog) {
      return Future<List<RoomListing>>.error(Exception('salas'));
    }
    return _inner.listRoomsByCity(cityId);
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
