import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/data/fake_database.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/features/catalog/data/fake_catalog_repository.dart';
import 'package:scapematch/features/catalog/data/supabase_catalog_repository.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/features/catalog/domain/house_listing.dart';
import 'package:scapematch/features/catalog/domain/room_category.dart';
import 'package:scapematch/features/cities/domain/city.dart';

import 'support/sample_clock.dart';

void main() {
  test(
    'listHouseListings keeps a house that has not published rooms',
    () async {
      const curitiba = City(
        id: 'curitiba',
        name: 'Curitiba',
        stateCode: 'PR',
        stateName: 'Paraná',
      );
      const londrina = City(
        id: 'londrina',
        name: 'Londrina',
        stateCode: 'PR',
        stateName: 'Paraná',
      );
      const withRooms = EscapeHouse(
        id: 'com',
        cityId: 'curitiba',
        name: 'Casa Com Sala',
        neighborhood: 'Centro',
        latitude: 0,
        longitude: 0,
        featuredRank: 2,
      );
      const withoutRooms = EscapeHouse(
        id: 'sem',
        cityId: 'curitiba',
        name: 'Casa Sem Sala',
        neighborhood: '',
        latitude: 0,
        longitude: 0,
      );
      const elsewhere = EscapeHouse(
        id: 'outra',
        cityId: 'londrina',
        name: 'Casa de Londrina',
        neighborhood: 'Centro',
        latitude: 0,
        longitude: 0,
      );
      const featured = EscapeHouse(
        id: 'destaque',
        cityId: 'curitiba',
        name: 'Zebra',
        neighborhood: 'Batel',
        latitude: 0,
        longitude: 0,
        featuredRank: 1,
      );
      const room = EscapeRoom(
        id: 'sala',
        houseId: 'com',
        name: 'Sala',
        theme: '',
        category: RoomCategory.mystery,
        capacity: 6,
        durationMinutes: 60,
        difficulty: Difficulty.medium,
        priceCents: 10000,
      );
      final catalog = FakeCatalogRepository(
        FakeDatabase(
          cities: const [curitiba, londrina],
          houses: const [withRooms, withoutRooms, elsewhere, featured],
          rooms: const [room],
          slots: const [],
          groups: const [],
        ),
        latency: Duration.zero,
      );

      final listings = await catalog.listHouseListings('curitiba');
      expect(listings.map((item) => item.house.id), ['destaque', 'com', 'sem']);
      expect(listings.map((item) => item.roomCount), [0, 1, 0]);
      expect(listings.every((item) => item.cityName == 'Curitiba'), isTrue);
      expect(housePlaceLabel(listings[1]), 'Curitiba · Centro');
      expect(housePlaceLabel(listings[2]), 'Curitiba');
      expect(houseRoomCountLabel(0), 'Sem salas ainda');
      expect(houseRoomCountLabel(1), '1 sala');
      expect(houseRoomCountLabel(3), '3 salas');
      expect(houseInitials('Ateliê Portão'), 'AP');
      expect(houseInitials('  ninja '), 'N');
      expect(houseInitials(''), '');

      final houses = await catalog.listHousesByCity('curitiba');
      expect(
        houses.map((house) => house.id),
        listings.map((item) => item.house.id),
      );
      expect(
        (await catalog.listRoomsByCity('curitiba')).map((item) => item.houseId),
        ['com'],
      );
      expect(
        (await catalog.listHouseListings('londrina')).single.house.id,
        'outra',
      );
      expect(await catalog.listHouseListings(''), isEmpty);
      expect(await catalog.listHouseListings('porto-alegre'), isEmpty);
    },
  );

  test(
    'sample houses in Curitiba stay listed with their room counts',
    () async {
      final catalog = FakeCatalogRepository(
        loadSampleDatabase(),
        latency: Duration.zero,
      );
      final listings = await catalog.listHouseListings(SampleIds.curitiba);
      expect(
        listings.map((item) => item.house.name),
        contains('Ninja Escape Room'),
      );
      expect(listings, isNotEmpty);
      for (final listing in listings) {
        final rooms = await catalog.listRoomsByHouse(listing.house.id);
        expect(listing.roomCount, rooms.length, reason: listing.house.name);
        expect(listing.roomCount, greaterThan(0), reason: listing.house.name);
        expect(listing.cityName, 'Curitiba');
      }
    },
  );

  test('vitrine keeps a partner without PagBank and drops a non-partner', () {
    final open = venuesOpenForCatalog([
      _venue(id: 'com', name: 'Casa Com Sala'),
      _venue(id: 'sem', name: 'Casa Sem Sala', neighborhood: ''),
      _venue(id: 'breve', name: 'Casa Sem Repasse', receivesPayments: false),
      _venue(id: 'legado', name: 'Casa Legada', includePayments: false),
      _venue(id: 'oculta', name: 'Só catálogo', isPartner: false),
      _venue(id: 'pendente', name: 'Pendente', status: 'pending'),
    ]);
    expect(open.map((row) => row['id']), ['com', 'sem', 'breve', 'legado']);

    final houses = [for (final row in open) houseFromRow(row)];
    final rooms = [
      roomFromRow({
        'id': 'sala-1',
        'venue_id': 'com',
        'name': 'Sala 1',
        'theme': '',
        'category': 'mystery',
        'game_type': 'escape-room',
        'capacity': 6,
        'minimum_players': 2,
        'duration_minutes': 60,
        'difficulty': 'medium',
        'price_cents': 10000,
        'cancel_window_minutes': 120,
        'accent': 0,
      }),
    ];
    final listings = assembleHouseListings(
      cityId: SampleIds.curitiba,
      cities: const {
        SampleIds.curitiba: City(
          id: SampleIds.curitiba,
          name: 'Curitiba',
          stateCode: 'PR',
          stateName: 'Paraná',
        ),
      },
      houses: houses,
      rooms: rooms,
    );

    expect(listings.map((item) => item.house.id), [
      'com',
      'legado',
      'breve',
      'sem',
    ]);
    expect(listings.singleWhere((item) => item.house.id == 'sem').roomCount, 0);
    expect(listings.singleWhere((item) => item.house.id == 'com').roomCount, 1);
    expect(
      listings.singleWhere((item) => item.house.id == 'legado').roomCount,
      0,
    );
    expect(
      listings
          .singleWhere((item) => item.house.id == 'breve')
          .house
          .receivesPayments,
      isFalse,
    );
  });
}

Map<String, dynamic> _venue({
  required String id,
  required String name,
  String neighborhood = 'Centro',
  bool receivesPayments = true,
  bool includePayments = true,
  bool? isPartner,
  String status = 'approved',
}) {
  return {
    'id': id,
    'city_id': SampleIds.curitiba,
    'name': name,
    'neighborhood': neighborhood,
    'street_address': 'Rua das Flores',
    'address_number': '10',
    'latitude': -25.43,
    'longitude': -49.27,
    'status': status,
    if (includePayments) 'receives_payments': receivesPayments,
    'finance_ready': receivesPayments,
    'is_partner': ?isPartner,
  };
}
