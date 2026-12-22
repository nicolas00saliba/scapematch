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

  /// Capa local da casa (`assets/...`). Vazio quando a capa é do Storage
  /// ou quando a casa ainda não tem capa própria.
  final String coverAsset;

  /// Capa da casa no Storage, em URL assinada.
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
        coverAsset: houseCoverAssetOf(house),
        coverUrl: houseCoverUrlOf(house),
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

/// Capa local da casa. Só o asset próprio; foto de sala nunca entra.
String houseCoverAssetOf(EscapeHouse house) {
  final path = house.coverImagePath.trim();
  if (path.startsWith('assets/')) return realPhotoAsset(path);
  return '';
}

/// Capa da casa no Storage. Só vale quando não há asset local.
String houseCoverUrlOf(EscapeHouse house) {
  if (houseCoverAssetOf(house).isNotEmpty) return '';
  final url = house.coverUrl.trim();
  if (url.startsWith('https://')) return url;
  return '';
}

/// Proporção do banner da casa no desktop. As artes aprovadas são 16:9;
/// ~2,2:1 ainda cabe o logo no centro sem o corte do antigo ~4:1.
const houseCoverDesktopAspect = 2.2;

/// Altura do banner no celular. Mantém o enquadramento que já existia.
const houseCoverMobileHeight = 200.0;

/// Altura do banner da casa. No desktop acompanha a largura (~2,2:1),
/// com teto e piso para não virar faixa nem ocupar a tela inteira.
double houseCoverBannerHeight({required double width, required bool desktop}) {
  if (!desktop) return houseCoverMobileHeight;
  if (width <= 0) return 360;
  return (width / houseCoverDesktopAspect).clamp(320.0, 520.0);
}

/// Caminho da capa no bucket `venue-covers`.
String venueCoverStoragePath(String venueId) => '$venueId/cover.jpg';

/// Verdadeiro quando [path] é o objeto da própria casa no Storage.
bool isVenueCoverStoragePath(String path, String venueId) {
  return path == venueCoverStoragePath(venueId);
}
