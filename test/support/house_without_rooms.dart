import 'package:scapematch/core/data/fake_database.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';

import 'sample_clock.dart';

/// Casa de Curitiba sem sala e sem logo, para a seção da Home.
const houseWithoutRoomsId = 'cwb-atelier-portao';

EscapeHouse houseWithoutRooms() {
  return const EscapeHouse(
    id: houseWithoutRoomsId,
    cityId: SampleIds.curitiba,
    name: 'Ateliê Portão',
    neighborhood: '',
    latitude: -25.474,
    longitude: -49.294,
  );
}

/// Catálogo de exemplo mais uma casa que ainda não publicou sala.
FakeDatabase databaseWithHouseWithoutRooms() {
  final sample = loadSampleDatabase();
  return FakeDatabase(
    cities: sample.cities,
    houses: [...sample.houses, houseWithoutRooms()],
    rooms: sample.rooms,
    slots: sample.slots,
    groups: sample.groups,
  );
}

/// Três casas em Curitiba: Ninja, Minos e a casa sem sala.
FakeDatabase threeCuritibaHouses() {
  final sample = loadSampleDatabase();
  const kept = {SampleIds.houseCwbRuaXv, 'cwb-batel'};
  return FakeDatabase(
    cities: sample.cities,
    houses: [
      ...sample.houses.where((house) => kept.contains(house.id)),
      houseWithoutRooms(),
    ],
    rooms: [
      for (final room in sample.rooms)
        if (kept.contains(room.houseId)) room,
    ],
    slots: sample.slots,
    groups: sample.groups,
  );
}
