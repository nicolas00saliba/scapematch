import 'package:scapematch/features/catalog/domain/house_listing.dart';
import 'package:scapematch/features/catalog/domain/room_listing.dart';
import 'package:scapematch/features/catalog/domain/unclaimed_house.dart';
import 'package:scapematch/features/cities/domain/city_search.dart';

/// Texto vazio combina com tudo. Acento, caixa e pontuação não separam.
bool matchesFoldedQuery(String haystack, String query) {
  final needle = foldMunicipalityQuery(query);
  if (needle.isEmpty) return true;
  return foldMunicipalityQuery(haystack).contains(needle);
}

/// Casa parceira: nome, bairro e cidade, como a faixa da Home já filtrava.
bool houseMatchesQuery(HouseListing listing, String query) {
  return matchesFoldedQuery(
    '${listing.house.name} ${listing.house.neighborhood} ${listing.cityName}',
    query,
  );
}

/// Sala: o nome da sala ou o da casa. Buscar a casa mostra as salas dela.
bool roomMatchesQuery(RoomListing listing, String query) {
  return matchesFoldedQuery(
    '${listing.room.name} ${listing.houseName}',
    query,
  );
}

/// Ficha ainda sem parceria: nome, cidade e endereço.
bool unclaimedMatchesQuery(UnclaimedHouse house, String query) {
  return matchesFoldedQuery(
    '${house.name} ${house.cityName} ${house.address}',
    query,
  );
}
