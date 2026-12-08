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
  });

  final EscapeHouse house;
  final String cityName;
  final int roomCount;
}

/// Bairro quando existe. Senão, o nome da cidade. Os dois vazios somem.
String housePlaceLabel(HouseListing listing) {
  final neighborhood = listing.house.neighborhood.trim();
  if (neighborhood.isNotEmpty) return neighborhood;
  return listing.cityName.trim();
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
/// [houses] já é o conjunto visível (aprovada, pagamento ligado). Uma sala
/// de casa fora dessa lista não cria cartão.
List<HouseListing> assembleHouseListings({
  required String cityId,
  required Map<String, City> cities,
  required Iterable<EscapeHouse> houses,
  required Iterable<EscapeRoom> rooms,
}) {
  if (cityId.isEmpty) return const [];
  final counts = <String, int>{};
  for (final room in rooms) {
    counts[room.houseId] = (counts[room.houseId] ?? 0) + 1;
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
      ),
  ];
}
