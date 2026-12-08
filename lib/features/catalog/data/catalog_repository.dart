import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/features/catalog/domain/house_listing.dart';
import 'package:scapematch/features/catalog/domain/open_slot.dart';
import 'package:scapematch/features/catalog/domain/room_listing.dart';
import 'package:scapematch/features/catalog/domain/time_slot.dart';

/// Houses, rooms, and time slots.
///
/// Kept separate from groups so a future version can fill this catalog
/// from an ExperienceSource per house without touching the group screens.
/// That source is a file, a partner feed, or an integration the house
/// allows. It is not a scraper of a live website. See docs/DADOS_REAIS.md.
abstract class CatalogRepository {
  Future<List<EscapeHouse>> listHousesByCity(String cityId);
  Future<List<EscapeRoom>> listRoomsByHouse(String houseId);
  Future<List<TimeSlot>> listSlotsByRoom(String roomId);

  /// Horários em que ainda dá para criar um grupo nesta casa.
  ///
  /// [now] vale para a demonstração. No banco, o relógio é o do servidor.
  Future<List<OpenSlot>> listOpenSlots(String houseId, {required DateTime now});

  /// Salas da cidade, com o nome da casa e da cidade já copiados.
  Future<List<RoomListing>> listRoomsByCity(String cityId);

  /// Casas visíveis da cidade, com a contagem de salas.
  ///
  /// Inclui casa aprovada que ainda não publicou sala. A visibilidade é a
  /// mesma de [listHousesByCity]: no banco, a vitrine e `receives_payments`.
  Future<List<HouseListing>> listHouseListings(String cityId);

  /// Uma sala pelo id, em qualquer cidade. Nulo se o id não existe.
  Future<RoomListing?> findRoom(String roomId);

  /// Casa, cidade e salas. Nulo se o id não está na vitrine.
  Future<HouseCatalog?> findHouse(String houseId);
}

/// O que o perfil da casa precisa do catálogo, numa leitura só.
class HouseCatalog {
  const HouseCatalog({
    required this.house,
    required this.cityName,
    required this.rooms,
  });

  final EscapeHouse house;
  final String cityName;
  final List<EscapeRoom> rooms;
}
