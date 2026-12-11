import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';

/// Sala pronta para um cartão: a sala, a casa e a cidade já juntas.
class RoomListing {
  const RoomListing({
    required this.room,
    required this.houseId,
    required this.houseName,
    required this.cityId,
    required this.cityName,
    this.houseNeighborhood = '',
    this.houseFeaturedRank,
    this.acceptsBookings = true,
  });

  final EscapeRoom room;
  final String houseId;
  final String houseName;
  final String cityId;
  final String cityName;

  /// Bairro da casa. Vazio deixa a linha só com a cidade.
  final String houseNeighborhood;

  /// Destaque da casa, quando o Admin marcou uma. Nulo fica de fora.
  final int? houseFeaturedRank;

  /// Falso na parceira sem PagBank. O botão mostra "Reservas em breve".
  final bool acceptsBookings;

  /// Sem PagBank ou sem preço publicado, não dá para reservar.
  bool get bookingsOpen => acceptsBookings && room.pricePublished;

  /// O botão desligado, nos dois casos, diz a mesma frase.
  String get bookingsClosedLabel => reservasEmBreveLabel;
}
