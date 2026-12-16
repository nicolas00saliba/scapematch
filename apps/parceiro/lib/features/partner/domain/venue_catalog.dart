import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch_parceiro/features/partner/domain/venue_duplicate.dart';

final venueCatalogProvider = Provider<List<CatalogHouse>>(
  (ref) => partnerCatalogSample,
);

/// Ficha pública do catálogo. Não é uma casa que já vende.
class CatalogHouse {
  const CatalogHouse({
    required this.id,
    required this.name,
    required this.cityName,
    required this.stateCode,
    this.cityId = '',
    this.address = '',
    this.ownedByOther = false,
    this.status = 'approved',
  });

  final String id;
  final String name;
  final String cityName;
  final String stateCode;
  final String cityId;
  final String address;

  /// Outra pessoa já é a dona. O OK vai para o Admin.
  final bool ownedByOther;

  /// `approved` segue no ar. Qualquer outro status continua na análise.
  final String status;

  String get place => '$cityName/$stateCode';
}

/// Amostra para a demonstração e os testes. O banco tem a lista inteira.
const partnerCatalogSample = <CatalogHouse>[
  CatalogHouse(
    id: 'ninja',
    name: 'Ninja Escape',
    cityName: 'Curitiba',
    stateCode: 'PR',
    cityId: 'curitiba',
    address: 'Rua 24 de Maio, 1025 - Rebouças',
  ),
  CatalogHouse(
    id: 'puzzle',
    name: 'Puzzle Room',
    cityName: 'Curitiba',
    stateCode: 'PR',
    cityId: 'curitiba',
    address: 'Rua Visconde de Nácar, 743',
  ),
  CatalogHouse(
    id: 'minos',
    name: 'Minos Escape Room',
    cityName: 'Curitiba',
    stateCode: 'PR',
    cityId: 'curitiba',
    address: 'Av. Sete de Setembro, 2131',
  ),
  CatalogHouse(
    id: 'fabrica',
    name: 'Fábrica Escape Room',
    cityName: 'Londrina',
    stateCode: 'PR',
    cityId: 'londrina-pr',
    address: 'Rua Serra da Canastra, 657',
  ),
  CatalogHouse(
    id: 'synapse',
    name: 'synapse',
    cityName: 'Arapoti',
    stateCode: 'PR',
    cityId: 'arapoti-pr',
  ),
];

/// Lista do começo do cadastro. Sem texto, mostra as casas. A busca
/// só filtra a partir de duas letras.
List<CatalogHouse> listedHouses(List<CatalogHouse> houses, String query) {
  final raw = unaccent(query).toLowerCase().trim();
  if (raw.length < 2) return houses;
  return searchVenueCatalog(houses, query);
}

/// Busca por nome ou cidade. Tolera acento e um nome parecido.
List<CatalogHouse> searchVenueCatalog(List<CatalogHouse> houses, String query) {
  final raw = unaccent(query).toLowerCase().trim();
  if (raw.length < 2) return const [];
  final norm = normalizeVenueName(query);
  final ranked = <(double, CatalogHouse)>[];
  for (final house in houses) {
    final name = normalizeVenueName(house.name);
    final city = unaccent('${house.cityName} ${house.stateCode}').toLowerCase();
    final contains = name.contains(norm) || city.contains(raw);
    final score = trigramSimilarity(name, norm);
    if (!contains && score < 0.34) continue;
    ranked.add((contains ? 1 + score : score, house));
  }
  ranked.sort((a, b) => b.$1.compareTo(a.$1));
  return [for (final row in ranked.take(12)) row.$2];
}

/// Casa do catálogo com o mesmo nome na cidade, para o aviso "É esta?".
CatalogHouse? suggestCatalogHouse({
  required List<CatalogHouse> houses,
  required String name,
  required String cityId,
}) {
  final norm = normalizeVenueName(name);
  if (norm.length < 3) return null;
  CatalogHouse? best;
  var bestScore = 0.0;
  for (final house in houses) {
    if (house.cityId.isNotEmpty && house.cityId != cityId) continue;
    final other = normalizeVenueName(house.name);
    if (other == norm || other.contains(norm) || norm.contains(other)) {
      return house;
    }
    final score = trigramSimilarity(other, norm);
    if (score >= 0.5 && score > bestScore) {
      best = house;
      bestScore = score;
    }
  }
  return best;
}
