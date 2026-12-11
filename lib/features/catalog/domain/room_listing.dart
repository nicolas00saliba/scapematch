import 'package:scapematch/features/catalog/domain/escape_room.dart';

/// Sala pronta para um cartão: a sala, a casa e a cidade já juntas.
class RoomListing {
  const RoomListing({
    required this.room,
    required this.houseId,
    required this.houseName,
    required this.cityId,
    required this.cityName,
    this.houseFeaturedRank,
    this.acceptsBookings = true,
  });

  final EscapeRoom room;
  final String houseId;
  final String houseName;
  final String cityId;
  final String cityName;

  /// Destaque da casa, quando o Admin marcou uma. Nulo fica de fora.
  final int? houseFeaturedRank;

  /// Falso na parceira sem PagBank. O botão mostra "Reservas em breve".
  final bool acceptsBookings;
}
