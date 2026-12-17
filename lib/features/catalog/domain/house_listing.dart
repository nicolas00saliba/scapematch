import 'package:scapematch/core/imaging/stock_photo.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/features/catalog/domain/feature_order.dart';
import 'package:scapematch/features/cities/domain/city.dart';

/// Casa visível na cidade, com a quantidade de salas já publicada.
///
/// Sala zero continua na lista. O catálogo de salas não a mostraria.
class HouseListing {
  const HouseListing({
    required this.house,
    required this.cityName,
    required this.roomCount,
    this.coverAsset = '',
    this.coverUrl = '',
  });

  final EscapeHouse house;
  final String cityName;
  final int roomCount;

  /// Foto de sala do app, quando não há foto que a casa subiu.
  final String coverAsset;

  /// Capa feita com a foto que a casa subiu, em URL assinada.
  final String coverUrl;
}

/// Cidade e, se houver, o bairro. A cidade vem primeiro.
///
/// Sem bairro fica só a cidade. Sem cidade fica o bairro. Os dois vazios
/// somem.
String housePlaceLabel(HouseListing listing) {
  return housePlaceText(
    city: listing.cityName,
    neighborhood: listing.house.neighborhood,
  );
}

/// 'Curitiba · Rebouças', ou só um dos dois quando o outro falta.
String housePlaceText({required String city, required String neighborhood}) {
  final place = city.trim();
  final area = neighborhood.trim();
  if (place.isEmpty) return area;
  if (area.isEmpty) return place;
  return '$place · $area';
}

/// "Sem salas ainda", "1 sala" ou "N salas".
String houseRoomCountLabel(int roomCount) {
  if (roomCount <= 0) return 'Sem salas ainda';
  if (roomCount == 1) return '1 sala';
  return '$roomCount salas';
}

/// Iniciais da marca quando a casa não tem logo. No máximo duas letras.
String houseInitials(String name) {
  final words = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .take(2);
  return words.map((word) => word[0].toUpperCase()).join();
}

/// Casas de uma cidade, na ordem de destaque, inclusive as sem sala.
///
/// [houses] já é o conjunto visível (parceira aprovada). Uma sala de casa
/// fora dessa lista não cria cartão. Sem PagBank, a casa continua aqui.
List<HouseListing> assembleHouseListings({
  required String cityId,
  required Map<String, City> cities,
  required Iterable<EscapeHouse> houses,
  required Iterable<EscapeRoom> rooms,
}) {
  if (cityId.isEmpty) return const [];
  final counts = <String, int>{};
  final roomsByHouse = <String, List<EscapeRoom>>{};
  for (final room in rooms) {
    counts[room.houseId] = (counts[room.houseId] ?? 0) + 1;
    roomsByHouse.putIfAbsent(room.houseId, () => []).add(room);
  }
  final inCity =
      [
        for (final house in houses)
          if (house.cityId == cityId) house,
      ]..sort(
        (a, b) =>
            compareFeatured(a.featuredRank, b.featuredRank, a.name, b.name),
      );
  return [
    for (final house in inCity)
      HouseListing(
        house: house,
        cityName: cities[house.cityId]?.name ?? '',
        roomCount: counts[house.id] ?? 0,
        coverAsset: houseCoverAssetFromRooms(
          roomsInFeaturedOrder(roomsByHouse[house.id] ?? const []),
        ),
        coverUrl: houseCoverUrlFromRooms(
          roomsInFeaturedOrder(roomsByHouse[house.id] ?? const []),
        ),
      ),
  ];
}

/// Salas na ordem de destaque, a mesma do perfil da casa. Estável no empate.
List<EscapeRoom> roomsInFeaturedOrder(Iterable<EscapeRoom> rooms) {
  final indexed = rooms.toList().asMap().entries.toList()
    ..sort((a, b) {
      final byFeatured = compareFeatured(
        a.value.featuredRank,
        b.value.featuredRank,
        a.value.name,
        b.value.name,
      );
      return byFeatured != 0 ? byFeatured : a.key.compareTo(b.key);
    });
  return [for (final entry in indexed) entry.value];
}

/// Capa da casa. A da Ninja é a foto da Missão (o izakaya). Nas outras,
/// a primeira foto de sala que não é a logo. Sem foto, vazio.
String houseCoverAssetFromRooms(Iterable<EscapeRoom> rooms) {
  String fallback = '';
  for (final room in rooms) {
    for (final asset in room.photoAssets) {
      if (realPhotoAsset(asset).isEmpty) continue;
      if (!_isRoomPhoto(asset, room)) continue;
      if (room.name == 'Missão Ninja') return asset;
      if (fallback.isEmpty) fallback = asset;
    }
  }
  return fallback;
}

/// Capa da casa feita com a foto que ela subiu: a primeira sala, na ordem de
/// destaque, que tem uma. Só vale quando a casa não tem foto oficial no app.
String houseCoverUrlFromRooms(Iterable<EscapeRoom> rooms) {
  if (houseCoverAssetFromRooms(rooms).isNotEmpty) return '';
  for (final room in rooms) {
    if (room.photoUrls.isNotEmpty) return room.photoUrls.first;
  }
  return '';
}

bool _isRoomPhoto(String asset, EscapeRoom room) {
  if (asset.isEmpty) return false;
  if (asset == room.logoAsset) return false;
  return !asset.contains('/logo.');
}
