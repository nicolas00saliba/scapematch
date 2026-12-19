import 'package:scapematch/core/geo/geo_point.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/domain/group_phase.dart';

/// Um grupo aberto para entrada, com a distância até a pessoa.
class NearbyGroup {
  const NearbyGroup({
    required this.group,
    required this.house,
    required this.distanceKm,
  });

  final Group group;
  final EscapeHouse house;
  final double distanceKm;

  GeoPoint get point => GeoPoint(house.latitude, house.longitude);
}

/// Grupo que o mapa ainda pode oferecer: formando ou confirmado com vaga.
///
/// Entra quem está em [GroupPhase.forming] ou [GroupPhase.readyToReserve],
/// sem cancelamento, com sessão futura e pelo menos uma vaga livre.
bool isOpenForNearbyMap(Group group, DateTime now) {
  if (group.isCancelled) {
    return false;
  }
  if (!now.isBefore(group.startsAt)) {
    return false;
  }
  if (group.openSeats < 1 || group.isFull) {
    return false;
  }
  final phase = group.phaseAt(now);
  return phase == GroupPhase.forming || phase == GroupPhase.readyToReserve;
}

/// Grupos com vaga aberta, dentro do raio, do mais perto ao mais longe.
List<NearbyGroup> formingWithinRadius({
  required List<Group> groups,
  required List<EscapeHouse> houses,
  required GeoPoint origin,
  required double radiusKm,
  required DateTime now,
}) {
  final byHouse = {for (final house in houses) house.id: house};
  final nearby = <NearbyGroup>[];
  for (final group in groups) {
    if (!isOpenForNearbyMap(group, now)) {
      continue;
    }
    final house = byHouse[group.houseId];
    if (house == null) {
      continue;
    }
    final distance = distanceKm(
      origin,
      GeoPoint(house.latitude, house.longitude),
    );
    if (distance > radiusKm) {
      continue;
    }
    nearby.add(NearbyGroup(group: group, house: house, distanceKm: distance));
  }
  nearby.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
  return nearby;
}

/// Cidade com grupo aberto para entrada cujo centro fica mais perto da pessoa.
///
/// Nulo quando nenhuma cidade tem grupo com vaga no mesmo critério do mapa.
String? nearestCityWithFormingGroups({
  required GeoPoint origin,
  required Map<String, GeoPoint> centers,
  required Iterable<Group> groups,
  required DateTime now,
}) {
  final openCities = <String>{
    for (final group in groups)
      if (isOpenForNearbyMap(group, now)) group.cityId,
  };
  String? best;
  var bestKm = double.infinity;
  for (final cityId in openCities) {
    final center = centers[cityId];
    if (center == null) {
      continue;
    }
    final km = distanceKm(origin, center);
    if (km < bestKm) {
      bestKm = km;
      best = cityId;
    }
  }
  return best;
}
