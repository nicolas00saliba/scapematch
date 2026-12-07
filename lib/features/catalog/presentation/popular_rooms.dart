import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/features/catalog/domain/feature_order.dart';
import 'package:scapematch/features/catalog/domain/room_listing.dart';

/// Ordem de exemplo na vitrine. Não é medição de procura.
const popularRoomRank = <String>[
  SampleIds.roomCwbCofre,
  'room-cwb-opera',
  SampleIds.roomSpMetro,
  'room-cwb-colecionador',
  'room-cwb-tumba',
  SampleIds.roomPoaEstufa,
  SampleIds.roomSpCobertura,
  'room-cwb-caldeira',
  'room-ldn-vector',
  'room-apt-gama',
];

List<RoomListing> rankPopularRooms(List<RoomListing> rooms) {
  final ranked = [...rooms];
  ranked.sort((a, b) {
    if (a.room.featuredRank != null || b.room.featuredRank != null) {
      final featured = compareFeatured(
        a.room.featuredRank,
        b.room.featuredRank,
        a.room.name,
        b.room.name,
      );
      if (a.room.featuredRank != b.room.featuredRank) return featured;
    }
    final aRank = popularRoomRank.indexOf(a.room.id);
    final bRank = popularRoomRank.indexOf(b.room.id);
    final aScore = aRank < 0 ? popularRoomRank.length : aRank;
    final bScore = bRank < 0 ? popularRoomRank.length : bRank;
    final byRank = aScore.compareTo(bScore);
    if (byRank != 0) {
      return byRank;
    }
    return a.room.name.compareTo(b.room.name);
  });
  if (ranked.length <= 8) {
    return ranked;
  }
  return ranked.sublist(0, 8);
}
