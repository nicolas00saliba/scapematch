import 'package:scapematch/core/supabase/row_values.dart';
import 'package:scapematch/features/catalog/data/catalog_repository.dart';
import 'package:scapematch/features/catalog/data/room_photo_urls.dart';
import 'package:scapematch/features/catalog/data/venue_cover_urls.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/catalog/domain/feature_order.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/features/catalog/domain/room_accent.dart';
import 'package:scapematch/features/catalog/domain/house_listing.dart';
import 'package:scapematch/features/catalog/domain/room_category.dart';
import 'package:scapematch/features/catalog/domain/room_listing.dart';
import 'package:scapematch/features/catalog/domain/open_schedule.dart';
import 'package:scapematch/features/catalog/domain/open_slot.dart';
import 'package:scapematch/features/catalog/domain/time_slot.dart';
import 'package:scapematch/features/catalog/domain/unclaimed_house.dart';
import 'package:scapematch/features/cities/domain/city.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Colunas da vitrine. Documento, telefone e renda não entram.
const venueVitrineColumns =
    'id, city_id, name, neighborhood, street_address, address_number, '
    'postal_code, latitude, longitude, category, badge, status, created_at, '
    'receives_payments, featured_rank, finance_ready, is_partner, '
    'logo_asset, logo_on_dark, cover_image_path';

const roomColumns =
    'id, venue_id, name, theme, category, game_type, capacity, '
    'minimum_players, duration_minutes, difficulty, price_cents, '
    'cancel_window_minutes, accent, featured_rank, vertical_image_path';

const sessionColumns = 'id, room_id, starts_at, availability, cancelled_at';

/// Casas aprovadas, salas e sessões. A casa de exemplo só aparece se o
/// seed da EscapeMatch Demo estiver no banco.
class SupabaseCatalogRepository implements CatalogRepository {
  SupabaseCatalogRepository(
    this._client, {
    RoomPhotoUrls? photos,
    VenueCoverUrls? covers,
  }) : _photos = photos ?? RoomPhotoUrls.fromClient(_client),
       _covers = covers ?? VenueCoverUrls.fromClient(_client);

  final SupabaseClient _client;

  /// Fotos que as casas subiram. Falha aqui não derruba o catálogo.
  final RoomPhotoUrls _photos;

  /// Capas que as casas subiram ao Storage.
  final VenueCoverUrls _covers;

  @override
  Future<List<EscapeHouse>> listHousesByCity(String cityId) async {
    final snap = await _load();
    final houses =
        [
          for (final house in snap.houses.values)
            if (house.cityId == cityId) house,
        ]..sort(
          (a, b) =>
              compareFeatured(a.featuredRank, b.featuredRank, a.name, b.name),
        );
    return houses;
  }

  @override
  Future<List<EscapeRoom>> listRoomsByHouse(String houseId) async {
    final snap = await _load();
    final rooms =
        [
          for (final room in snap.rooms.values)
            if (room.houseId == houseId) room,
        ]..sort(
          (a, b) =>
              compareFeatured(a.featuredRank, b.featuredRank, a.name, b.name),
        );
    return rooms;
  }

  @override
  Future<List<UnclaimedHouse>> listUnclaimedByCity(String cityId) async {
    final raw = await _client.rpc(
      'list_unclaimed_catalog',
      params: {'p_city_id': cityId},
    );
    if (raw is! List) return const [];
    return [
      for (final row in raw)
        if (row is Map) unclaimedFromRow(row),
    ];
  }

  @override
  Future<UnclaimedHouse?> findUnclaimed(String id) async {
    final raw = await _client.rpc(
      'unclaimed_catalog_house',
      params: {'p_id': id},
    );
    if (raw is! List || raw.isEmpty || raw.first is! Map) return null;
    return unclaimedFromRow(raw.first as Map);
  }

  @override
  Future<UnclaimedHouse> requestCatalogPlay(String id) async {
    final raw = await _client.rpc(
      'request_catalog_play',
      params: {'p_catalog_id': id},
    );
    final current = await findUnclaimed(id);
    if (current == null) {
      throw StateError('casa fora do catálogo');
    }
    final count = raw is Map && raw['interest_count'] is num
        ? (raw['interest_count'] as num).toInt()
        : current.interestCount;
    return current.copyWith(interestCount: count, requestedByMe: true);
  }

  @override
  Future<List<OpenSlot>> listOpenSlots(
    String houseId, {
    required DateTime now,
  }) async {
    // O filtro de passado, reserva e sessão removida é o do banco.
    final raw = await _client.rpc(
      'venue_open_slots',
      params: {'p_venue_id': houseId},
    );
    if (raw is! List) return const [];
    return [
      for (final row in raw)
        if (row is Map)
          OpenSlot(
            slot: TimeSlot(
              id: row['session_id'] as String,
              roomId: row['room_id'] as String,
              startsAt: dateTimeOf(row['starts_at'])!,
            ),
            day: calendarDayFromText(row['day'].toString()),
            timeLabel: row['starts_hm'] as String,
            nearStart: row['near_start'] == true,
            openGroupId: row['group_id'] as String?,
            spotsLeft: row['spots_left'] == null
                ? null
                : (row['spots_left'] as num).toInt(),
          ),
    ];
  }

  @override
  Future<List<TimeSlot>> listSlotsByRoom(String roomId) async {
    final snap = await _load();
    final slots = [
      for (final slot in snap.slots)
        if (slot.roomId == roomId) slot,
    ]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return slots;
  }

  @override
  Future<List<HouseListing>> listHouseListings(String cityId) async {
    final snap = await _load();
    return assembleHouseListings(
      cityId: cityId,
      cities: snap.cities,
      houses: snap.houses.values,
      rooms: snap.rooms.values,
    );
  }

  @override
  Future<List<RoomListing>> listRoomsByCity(String cityId) async {
    final snap = await _load();
    final listings =
        [
          for (final room in snap.rooms.values)
            if (snap.houses[room.houseId]?.cityId == cityId)
              snap.listing(room.id)!,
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
  Future<RoomListing?> findRoom(String roomId) async {
    final snap = await _load();
    return snap.listing(roomId);
  }

  @override
  Future<HouseCatalog?> findHouse(String houseId) async {
    final snap = await _load();
    final house = snap.houses[houseId];
    if (house == null) return null;
    final rooms =
        [
          for (final room in snap.rooms.values)
            if (room.houseId == houseId) room,
        ]..sort(
          (a, b) =>
              compareFeatured(a.featuredRank, b.featuredRank, a.name, b.name),
        );
    return HouseCatalog(
      house: house,
      cityName: snap.cities[house.cityId]?.name ?? house.cityId,
      rooms: rooms,
    );
  }

  Future<_CatalogSnap> _load() async {
    final venues = await _client
        .from('venues_vitrine')
        .select(venueVitrineColumns)
        .eq('status', 'approved');
    final openVenues = venuesOpenForCatalog(venues);
    // A tabela cities tem 5571 municípios. A API corta em 1000 linhas,
    // então Curitiba vinha e Londrina não. Só pedimos as cidades das casas.
    final cityIds = <String>{
      for (final row in openVenues)
        if (row['city_id'] is String && (row['city_id'] as String).isNotEmpty)
          row['city_id'] as String,
    };
    final cities = cityIds.isEmpty
        ? const <Map<String, dynamic>>[]
        : await _client
              .from('cities')
              .select('id, name, state_code, state_name')
              .inFilter('id', cityIds.toList());
    final venueIds = <String>{
      for (final row in openVenues) row['id'] as String,
    };
    final rooms = venueIds.isEmpty
        ? const <Map<String, dynamic>>[]
        : await _client
              .from('rooms')
              .select(roomColumns)
              .inFilter('venue_id', venueIds.toList());
    final roomIds = <String>{for (final row in rooms) row['id'] as String};
    final sessions = roomIds.isEmpty
        ? const <Map<String, dynamic>>[]
        : await _client
              .from('room_sessions')
              .select(sessionColumns)
              .inFilter('room_id', roomIds.toList())
              .isFilter('cancelled_at', null);
    final photoUrls = await _photos.forRooms(roomIds);
    final verticalResolved = await _photos.resolvePaths([
      for (final row in rooms) textOf(row['vertical_image_path']),
    ]);
    final built = <EscapeRoom>[
      for (final row in rooms)
        roomFromRow(
          row,
          photoUrls: splitRoomPhotoSources(
            photoUrls[row['id'] as String] ?? const <String>[],
          ).photoUrls,
          photoAssets: splitRoomPhotoSources(
            photoUrls[row['id'] as String] ?? const <String>[],
          ).photoAssets,
          photoPaths: photoUrls[row['id'] as String] ?? const <String>[],
          verticalImageUrl: resolvedVerticalArt(
            textOf(row['vertical_image_path']),
            verticalResolved,
          ).url,
        ),
    ];
    final rated = await attachRoomRatings(_client, built);
    final houses = {
      for (final row in openVenues) row['id'] as String: houseFromRow(row),
    };
    final signedCovers = await _covers.forPaths([
      for (final house in houses.values)
        if (house.coverImagePath.isNotEmpty &&
            !house.coverImagePath.startsWith('assets/'))
          house.coverImagePath,
    ]);
    return _CatalogSnap(
      cities: {for (final row in cities) row['id'] as String: cityFromRow(row)},
      houses: {
        for (final entry in houses.entries)
          entry.key: entry.value.copyWith(
            coverUrl: signedCovers[entry.value.coverImagePath] ?? '',
          ),
      },
      rooms: {for (final room in rated) room.id: room},
      slots: [
        for (final row in sessions)
          if (row['starts_at'] != null)
            TimeSlot(
              id: row['id'] as String,
              roomId: row['room_id'] as String,
              startsAt: dateTimeOf(row['starts_at'])!,
            ),
      ],
    );
  }
}

class _CatalogSnap {
  _CatalogSnap({
    required this.cities,
    required this.houses,
    required this.rooms,
    required this.slots,
  });

  final Map<String, City> cities;
  final Map<String, EscapeHouse> houses;
  final Map<String, EscapeRoom> rooms;
  final List<TimeSlot> slots;

  RoomListing? listing(String roomId) {
    final room = rooms[roomId];
    if (room == null) return null;
    final house = houses[room.houseId];
    if (house == null) return null;
    final city = cities[house.cityId];
    return RoomListing(
      room: room,
      houseId: house.id,
      houseName: house.name,
      cityId: house.cityId,
      cityName: city?.name ?? house.cityId,
      houseNeighborhood: house.neighborhood,
      houseFeaturedRank: house.featuredRank,
      acceptsBookings: house.receivesPayments,
    );
  }
}

UnclaimedHouse unclaimedFromRow(Map<dynamic, dynamic> row) {
  final count = row['interest_count'];
  return UnclaimedHouse(
    id: row['id'] as String,
    name: textOf(row['name']),
    cityId: textOf(row['city_id']),
    cityName: textOf(row['city_name']),
    address: textOf(row['address']),
    website: textOf(row['website']),
    instagram: textOf(row['instagram']),
    interestCount: count is num ? count.toInt() : 0,
    requestedByMe: row['requested_by_me'] == true,
  );
}

City cityFromRow(Map<String, dynamic> row) {
  return City(
    id: row['id'] as String,
    name: textOf(row['name']),
    stateCode: textOf(row['state_code']),
    stateName: textOf(row['state_name']),
  );
}

/// Casas da vitrine que o app mostra no mapa, na Home e na busca.
///
/// Parceira aprovada entra mesmo com `receives_payments` falso. Nesse
/// caso o cartão mostra [reservasEmBreveLabel] e a reserva fica desligada.
List<Map<String, dynamic>> venuesOpenForCatalog(
  Iterable<Map<String, dynamic>> rows,
) {
  return [
    for (final row in rows)
      if (venueListedForPlayers(row)) Map<String, dynamic>.from(row),
  ];
}

EscapeHouse houseFromRow(Map<String, dynamic> row) {
  return EscapeHouse(
    id: row['id'] as String,
    cityId: textOf(row['city_id']),
    name: textOf(row['name']),
    neighborhood: textOf(row['neighborhood']),
    latitude: doubleOf(row['latitude']),
    longitude: doubleOf(row['longitude']),
    streetAddress: streetLine(
      street: textOf(row['street_address']),
      number: textOf(row['address_number']),
    ),
    receivesPayments: venueReceivesGroups(row),
    financeReady: venueFinanceReady(row),
    featuredRank: optionalRank(row['featured_rank']),
    logoAsset: textOf(row['logo_asset']),
    logoOnDark: row['logo_on_dark'] == true,
    coverImagePath: textOf(row['cover_image_path']),
  );
}

EscapeRoom roomFromRow(
  Map<String, dynamic> row, {
  List<String> photoUrls = const [],
  List<String> photoAssets = const [],
  List<String> photoPaths = const [],
  String verticalImageUrl = '',
}) {
  return EscapeRoom(
    id: row['id'] as String,
    houseId: textOf(row['venue_id']),
    name: textOf(row['name']),
    theme: textOf(row['theme']),
    category:
        roomCategoryByName(textOf(row['category'])) ?? RoomCategory.mystery,
    capacity: intOf(row['capacity'], fallback: 2),
    minimumPlayers: intOf(row['minimum_players'], fallback: 2),
    durationMinutes: intOf(row['duration_minutes'], fallback: 60),
    difficulty: difficultyOf(textOf(row['difficulty'])),
    priceCents: intOf(row['price_cents']),
    pricePublished: row['price_cents'] != null,
    gameType: textOf(row['game_type']).isEmpty
        ? 'escape-room'
        : textOf(row['game_type']),
    cancelWindow: Duration(
      minutes: intOf(row['cancel_window_minutes'], fallback: 120),
    ),
    accent: roomAccentFromColumn(intOf(row['accent'])),
    featuredRank: optionalRank(row['featured_rank']),
    photoUrls: photoUrls,
    photoAssets: photoAssets,
    photoPaths: photoPaths,
    verticalImagePath: textOf(row['vertical_image_path']),
    verticalImageUrl: verticalImageUrl,
  );
}

/// Lê o agregado público. Flag desligada ou falha de rede deixa a sala sem nota.
Future<List<EscapeRoom>> attachRoomRatings(
  SupabaseClient client,
  List<EscapeRoom> rooms,
) async {
  if (rooms.isEmpty) return rooms;
  try {
    final rows = await client
        .from('room_rating_rollups')
        .select('room_id, review_count, sum_overall')
        .inFilter('room_id', [for (final room in rooms) room.id]);
    final byId = <String, RoomRating>{};
    for (final row in rows) {
      final count = intOf(row['review_count']);
      if (count <= 0) continue;
      final id = row['room_id'];
      if (id is! String) continue;
      byId[id] = RoomRating(
        average: doubleOf(row['sum_overall']) / count,
        count: count,
      );
    }
    if (byId.isEmpty) return rooms;
    return [
      for (final room in rooms)
        byId[room.id] == null ? room : room.withRating(byId[room.id]),
    ];
  } on Object {
    return rooms;
  }
}

Difficulty difficultyOf(String raw) {
  return switch (raw) {
    'easy' => Difficulty.easy,
    'hard' => Difficulty.hard,
    _ => Difficulty.medium,
  };
}
