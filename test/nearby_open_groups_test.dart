import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/geo/geo_point.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/domain/group_phase.dart';
import 'package:scapematch/features/map/domain/nearby_group.dart';
import 'package:scapematch/features/map/presentation/live_map_messages.dart';

void main() {
  final now = DateTime(2026, 12, 19, 18);
  final origin = const GeoPoint(-25.4284, -49.2733);
  const house = EscapeHouse(
    id: 'house-minos',
    cityId: 'curitiba',
    name: 'Minos Escape Room',
    neighborhood: 'Centro',
    latitude: -25.4406100,
    longitude: -49.2746436,
  );
  const otherHouse = EscapeHouse(
    id: 'house-londrina',
    cityId: 'londrina',
    name: 'Fábrica',
    neighborhood: 'Centro',
    latitude: -23.3012,
    longitude: -51.2032,
  );

  List<NearbyGroup> nearby(List<Group> groups, {List<EscapeHouse>? houses}) {
    return formingWithinRadius(
      groups: groups,
      houses: houses ?? const [house, otherHouse],
      origin: origin,
      radiusKm: 20,
      now: now,
    );
  }

  test('grupo se formando com vaga aparece no mapa', () {
    final group = _group(
      id: 'forming-open',
      filledSpots: 2,
      minimumSpots: 4,
      totalSpots: 5,
      startsAt: now.add(const Duration(hours: 20)),
      closesAt: now.add(const Duration(hours: 6)),
    );
    expect(group.phaseAt(now), GroupPhase.forming);
    expect(group.openSeats, greaterThan(0));

    final found = nearby([group]);
    expect(found.map((item) => item.group.id), ['forming-open']);
  });

  test('grupo confirmado com confirmedAt e vaga livre aparece no mapa', () {
    final group = _group(
      id: 'confirmed-at',
      filledSpots: 3,
      minimumSpots: 5,
      totalSpots: 5,
      confirmedAt: now.subtract(const Duration(hours: 2)),
      startsAt: DateTime(2026, 12, 20, 16),
    );
    expect(group.confirmedAt, isNotNull);
    expect(group.filledSpots, lessThan(group.minimumSpots));
    expect(group.phaseAt(now), GroupPhase.readyToReserve);
    expect(group.openSeats, 2);

    final found = nearby([group]);
    expect(found.map((item) => item.group.id), ['confirmed-at']);
  });

  test('grupo confirmado pelo mínimo com vaga livre aparece no mapa', () {
    final group = _group(
      id: 'confirmed-min',
      filledSpots: 4,
      minimumSpots: 4,
      totalSpots: 5,
      startsAt: DateTime(2026, 12, 20, 16),
    );
    expect(group.confirmedAt, isNull);
    expect(group.phaseAt(now), GroupPhase.readyToReserve);
    expect(group.openSeats, 1);

    final found = nearby([group]);
    expect(found.map((item) => item.group.id), ['confirmed-min']);
  });

  test('grupo lotado, cancelado, expirado ou já iniciado não aparece', () {
    final full = _group(
      id: 'full',
      filledSpots: 5,
      minimumSpots: 4,
      totalSpots: 5,
      confirmedAt: now.subtract(const Duration(hours: 1)),
      startsAt: now.add(const Duration(hours: 20)),
    );
    final cancelled = _group(
      id: 'cancelled',
      filledSpots: 3,
      minimumSpots: 4,
      totalSpots: 5,
      cancelledAt: now.subtract(const Duration(hours: 1)),
      startsAt: now.add(const Duration(hours: 20)),
    );
    final expired = _group(
      id: 'expired',
      filledSpots: 2,
      minimumSpots: 4,
      totalSpots: 5,
      closesAt: now.subtract(const Duration(minutes: 5)),
      startsAt: now.add(const Duration(hours: 20)),
    );
    final started = _group(
      id: 'started',
      filledSpots: 4,
      minimumSpots: 4,
      totalSpots: 5,
      confirmedAt: now.subtract(const Duration(days: 1)),
      startsAt: now.subtract(const Duration(minutes: 10)),
    );

    expect(full.isFull, isTrue);
    expect(cancelled.phaseAt(now), GroupPhase.cancelled);
    expect(expired.phaseAt(now), GroupPhase.cancelled);
    expect(started.phaseAt(now), GroupPhase.readyToReserve);
    expect(now.isBefore(started.startsAt), isFalse);

    expect(nearby([full, cancelled, expired, started]), isEmpty);
  });

  test('sugestão de cidade mais próxima usa o mesmo critério de vagas', () {
    final confirmedOpen = _group(
      id: 'londrina-confirmed',
      cityId: 'londrina',
      houseId: otherHouse.id,
      filledSpots: 4,
      minimumSpots: 4,
      totalSpots: 5,
      confirmedAt: now.subtract(const Duration(hours: 3)),
      startsAt: now.add(const Duration(days: 1)),
    );
    final curitibaFull = _group(
      id: 'curitiba-full',
      filledSpots: 5,
      minimumSpots: 4,
      totalSpots: 5,
      confirmedAt: now.subtract(const Duration(hours: 3)),
      startsAt: now.add(const Duration(days: 1)),
    );
    final curitibaStarted = _group(
      id: 'curitiba-started',
      filledSpots: 2,
      minimumSpots: 4,
      totalSpots: 5,
      startsAt: now.subtract(const Duration(minutes: 1)),
      closesAt: now.subtract(const Duration(hours: 2)),
    );

    expect(confirmedOpen.phaseAt(now), GroupPhase.readyToReserve);
    expect(
      nearestCityWithFormingGroups(
        origin: origin,
        centers: cityCenters,
        groups: [confirmedOpen, curitibaFull, curitibaStarted],
        now: now,
      ),
      'londrina',
    );
    expect(
      nearestCityWithFormingGroups(
        origin: origin,
        centers: cityCenters,
        groups: [curitibaFull, curitibaStarted],
        now: now,
      ),
      isNull,
    );
  });

  test('textos do mapa falam em grupos com vagas', () {
    expect(LiveMapMessages.emptyRadius, 'Nenhum grupo com vagas neste raio.');
    expect(LiveMapMessages.nearbyCount(0), LiveMapMessages.emptyRadius);
    expect(LiveMapMessages.nearbyCount(1), '1 grupo com vagas');
    expect(LiveMapMessages.nearbyCount(3), '3 grupos com vagas');
    expect(
      LiveMapMessages.forming(0, 'Curitiba'),
      'Nenhum grupo com vagas agora em Curitiba',
    );
    expect(
      LiveMapMessages.pinSemantics(
        house: 'Minos',
        formingCount: 2,
        priceCents: 10000,
      ),
      'Minos, 2 grupos com vagas',
    );
  });
}

Group _group({
  required String id,
  required int filledSpots,
  required int minimumSpots,
  required int totalSpots,
  required DateTime startsAt,
  String cityId = 'curitiba',
  String houseId = 'house-minos',
  DateTime? confirmedAt,
  DateTime? cancelledAt,
  DateTime? closesAt,
}) {
  return Group(
    id: id,
    cityId: cityId,
    cityName: cityId == 'londrina' ? 'Londrina' : 'Curitiba',
    houseId: houseId,
    houseName: 'Casa',
    neighborhood: 'Centro',
    roomId: 'room-$id',
    roomName: 'Sala $id',
    roomTheme: 'Tema',
    roomCapacity: totalSpots,
    durationMinutes: 60,
    difficulty: Difficulty.medium,
    slotId: 'slot-$id',
    startsAt: startsAt,
    filledSpots: filledSpots,
    totalSpots: totalSpots,
    participants: const [],
    priceCents: 10000,
    minimumSpots: minimumSpots,
    confirmedAt: confirmedAt,
    cancelledAt: cancelledAt,
    closesAt: closesAt ?? startsAt.subtract(const Duration(hours: 24)),
  );
}
