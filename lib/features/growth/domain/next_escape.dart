import 'package:scapematch/features/catalog/domain/room_listing.dart';
import 'package:scapematch/features/catalog/presentation/room_labels.dart';
import 'package:scapematch/features/groups/domain/attendance.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/scape_points/domain/passport_book.dart';

/// Sala da cidade que a pessoa ainda não jogou, para a próxima fuga.
class NextEscapeRoom {
  const NextEscapeRoom({
    required this.roomId,
    required this.name,
    required this.houseName,
    required this.priceCents,
    required this.coverAsset,
    this.coverUrl = '',
  });

  final String roomId;
  final String name;
  final String houseName;
  final int priceCents;
  final String coverAsset;

  /// Foto que a casa subiu. Vazio quando a sala só tem arquivo local.
  final String coverUrl;
}

/// Salas já jogadas de verdade: carimbo do passaporte, presença confirmada
/// ou sessão encerrada em que a pessoa ainda ocupava a cadeira.
Set<String> playedRoomIds({
  required Iterable<Group> groups,
  required DateTime now,
  PassportBook? passport,
  String? userId,
}) {
  final played = <String>{};
  if (passport != null && passport.enabled && !passport.isSample) {
    for (final stamp in passport.stamps) {
      if (stamp.roomId.isNotEmpty) played.add(stamp.roomId);
    }
  }
  for (final group in groups) {
    if (!_viewerPlayed(group, now, userId)) continue;
    if (group.roomId.isNotEmpty) played.add(group.roomId);
  }
  return played;
}

bool _viewerPlayed(Group group, DateTime now, String? userId) {
  for (final person in group.participants) {
    final viewer =
        person.isLocalUser || (userId != null && person.userId == userId);
    if (!viewer || !person.occupiesSeat) continue;
    if (person.attendance == AttendanceStatus.confirmed) return true;
    if (!now.isBefore(group.endsAt)) return true;
  }
  return false;
}

/// Até [limit] salas abertas da cidade, fora da sala atual e das já jogadas.
/// Lista vazia quando não há o que mostrar. Não completa com sala inventada.
List<NextEscapeRoom> nextEscapeRooms({
  required Iterable<RoomListing> rooms,
  required Set<String> playedRoomIds,
  String? skipRoomId,
  int limit = 3,
}) {
  final cap = limit < 1 ? 1 : limit;
  final picks = <NextEscapeRoom>[];
  for (final listing in rooms) {
    final room = listing.room;
    if (!listing.bookingsOpen || !room.pricePublished) continue;
    if (room.id.isEmpty || room.id == skipRoomId) continue;
    if (playedRoomIds.contains(room.id)) continue;
    picks.add(
      NextEscapeRoom(
        roomId: room.id,
        name: room.name,
        houseName: listing.houseName,
        priceCents: room.priceCents,
        coverAsset: roomLandscapeAsset(roomCoverAsset(room)),
        coverUrl: roomCoverUrl(room),
      ),
    );
    if (picks.length == cap) break;
  }
  return picks;
}
