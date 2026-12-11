import 'package:scapematch/core/data/fake_database.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/features/catalog/data/catalog_repository.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/catalog/domain/feature_order.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/features/catalog/domain/house_listing.dart';
import 'package:scapematch/features/catalog/domain/open_schedule.dart';
import 'package:scapematch/features/catalog/domain/open_slot.dart';
import 'package:scapematch/features/catalog/domain/room_listing.dart';
import 'package:scapematch/features/catalog/domain/time_slot.dart';
import 'package:scapematch/features/catalog/domain/unclaimed_house.dart';
import 'package:scapematch/features/groups/domain/attendance.dart';
import 'package:scapematch/features/groups/domain/group.dart';

class FakeCatalogRepository implements CatalogRepository {
  FakeCatalogRepository(
    this._database, {
    this.latency = const Duration(milliseconds: 280),
  });

  final FakeDatabase _database;
  final Duration latency;
  final List<UnclaimedHouse> _unclaimed = List.of(sampleUnclaimedHouses);
  final Set<String> _requested = {};

  @override
  Future<List<EscapeHouse>> listHousesByCity(String cityId) async {
    await _pause();
    final houses =
        _database.houses.where((house) => house.cityId == cityId).toList()
          ..sort(
            (a, b) =>
                compareFeatured(a.featuredRank, b.featuredRank, a.name, b.name),
          );
    return houses;
  }

  @override
  Future<List<EscapeRoom>> listRoomsByHouse(String houseId) async {
    await _pause();
    final rooms =
        _database.rooms.where((room) => room.houseId == houseId).toList()..sort(
          (a, b) =>
              compareFeatured(a.featuredRank, b.featuredRank, a.name, b.name),
        );
    return rooms;
  }

  @override
  Future<List<TimeSlot>> listSlotsByRoom(String roomId) async {
    await _pause();
    final slots =
        _database.slots
            .where((slot) => slot.roomId == roomId && slot.active)
            .toList()
          ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return slots;
  }

  @override
  Future<List<OpenSlot>> listOpenSlots(
    String houseId, {
    required DateTime now,
  }) async {
    await _pause();
    final roomIds = <String>{
      for (final room in _database.rooms)
        if (room.houseId == houseId) room.id,
    };
    return bookableSlots(
      slots: [
        for (final slot in _database.slots)
          if (roomIds.contains(slot.roomId)) slot,
      ],
      occupancy: [
        for (final group in _database.groups)
          if (roomIds.contains(group.roomId))
            SlotOccupancy(
              slotId: group.slotId,
              roomId: group.roomId,
              startsAt: group.startsAt,
              cancelled: group.isCancelled,
              groupId: group.id,
              totalSpots: group.totalSpots,
              paidSpots: _paidSeats(group),
            ),
      ],
      now: now,
    );
  }

  @override
  Future<List<HouseListing>> listHouseListings(String cityId) async {
    await _pause();
    return assembleHouseListings(
      cityId: cityId,
      cities: {for (final city in _database.cities) city.id: city},
      houses: _database.houses,
      rooms: _database.rooms,
    );
  }

  @override
  Future<List<RoomListing>> listRoomsByCity(String cityId) async {
    await _pause();
    final listings =
        <RoomListing>[
          for (final house in _database.houses)
            if (house.cityId == cityId)
              for (final room in _database.rooms)
                if (room.houseId == house.id) _listing(room, house),
        ]..sort(
          (a, b) => compareFeatured(
            a.room.featuredRank,
            b.room.featuredRank,
            a.room.name,
            b.room.name,
          ),
        );
    return listings;
  }

  @override
  Future<HouseCatalog?> findHouse(String houseId) async {
    await _pause();
    EscapeHouse? house;
    for (final item in _database.houses) {
      if (item.id == houseId) {
        house = item;
        break;
      }
    }
    if (house == null) return null;
    var cityName = house.cityId;
    for (final city in _database.cities) {
      if (city.id == house.cityId) {
        cityName = city.name;
        break;
      }
    }
    final rooms =
        _database.rooms.where((room) => room.houseId == houseId).toList()..sort(
          (a, b) =>
              compareFeatured(a.featuredRank, b.featuredRank, a.name, b.name),
        );
    return HouseCatalog(house: house, cityName: cityName, rooms: rooms);
  }

  @override
  Future<List<UnclaimedHouse>> listUnclaimedByCity(String cityId) async {
    await _pause();
    return [
      for (final house in _unclaimed)
        if (house.cityId == cityId) _withRequest(house),
    ];
  }

  @override
  Future<UnclaimedHouse?> findUnclaimed(String id) async {
    await _pause();
    for (final house in _unclaimed) {
      if (house.id == id) return _withRequest(house);
    }
    return null;
  }

  @override
  Future<UnclaimedHouse> requestCatalogPlay(String id) async {
    await _pause();
    for (var index = 0; index < _unclaimed.length; index++) {
      final house = _unclaimed[index];
      if (house.id != id) continue;
      if (_requested.add(id)) {
        _unclaimed[index] = house.copyWith(
          interestCount: house.interestCount + 1,
          requestedByMe: true,
        );
      }
      return _unclaimed[index];
    }
    throw StateError('casa fora do catálogo');
  }

  UnclaimedHouse _withRequest(UnclaimedHouse house) {
    if (!_requested.contains(house.id)) return house;
    return house.copyWith(requestedByMe: true);
  }

  @override
  Future<RoomListing?> findRoom(String roomId) async {
    await _pause();
    for (final room in _database.rooms) {
      if (room.id != roomId) {
        continue;
      }
      for (final house in _database.houses) {
        if (house.id == room.houseId) {
          return _listing(room, house);
        }
      }
    }
    return null;
  }

  /// Grava o preço por pessoa nesta sessão. A ficha da sala lê o mesmo objeto.
  Future<void> updatePrice(String roomId, int priceCents) async {
    await _pause();
    final room = _database.roomById(roomId);
    if (room == null) {
      throw StateError('Sala não encontrada.');
    }
    _database.replaceRoom(room.copyWith(priceCents: priceCents));
  }

  /// Abre um horário nesta sessão. Criar grupo passa a oferecer esse horário.
  Future<TimeSlot> addSlot(String roomId, DateTime startsAt) async {
    await _pause();
    if (_database.roomById(roomId) == null) {
      throw StateError('Sala não encontrada.');
    }
    return _database.addSlot(roomId: roomId, startsAt: startsAt);
  }

  RoomListing _listing(EscapeRoom room, EscapeHouse house) {
    var cityName = '';
    for (final city in _database.cities) {
      if (city.id == house.cityId) {
        cityName = city.name;
        break;
      }
    }
    return RoomListing(
      room: room,
      houseId: house.id,
      houseName: house.name,
      cityId: house.cityId,
      cityName: cityName,
      houseNeighborhood: house.neighborhood,
      houseFeaturedRank: house.featuredRank,
      acceptsBookings: house.receivesPayments,
    );
  }

  Future<void> _pause() {
    if (latency == Duration.zero) {
      return Future<void>.value();
    }
    return Future<void>.delayed(latency);
  }
}

/// Fichas públicas usadas na demonstração. Não são parceiras.
const sampleUnclaimedHouses = <UnclaimedHouse>[
  UnclaimedHouse(
    id: 'cat-escape-60-cwb',
    name: 'Escape 60',
    cityId: SampleIds.curitiba,
    cityName: 'Curitiba',
    address: 'Av. Pres. Getúlio Vargas, 1405 - Rebouças',
    website: 'https://escape60.com.br/unidades/unidade-parana-curitiba/',
    instagram: 'https://www.instagram.com/escape60oficial/',
    interestCount: 23,
  ),
  UnclaimedHouse(
    id: 'cat-charada-sp',
    name: 'Charada Escapes',
    cityId: SampleIds.saoPaulo,
    cityName: 'São Paulo',
    address: 'Av. São João, 2073 - Santa Cecilia',
    website: 'http://charadaescapes.com.br/',
    instagram: 'https://www.instagram.com/charadaescapes/',
    interestCount: 4,
  ),
  UnclaimedHouse(
    id: 'cat-sem-link-sp',
    name: 'Casa sem página',
    cityId: SampleIds.saoPaulo,
    cityName: 'São Paulo',
    interestCount: 1,
  ),
];

int _paidSeats(Group group) {
  var paid = 0;
  for (final person in group.participants) {
    if (!person.occupiesSeat) continue;
    if (person.payment == PaymentStatus.paid ||
        person.payment == PaymentStatus.reserved) {
      paid += 1;
    }
  }
  return paid;
}
