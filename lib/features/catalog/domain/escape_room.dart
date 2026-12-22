import 'dart:typed_data';

import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/catalog/domain/room_category.dart';
import 'package:scapematch/features/catalog/domain/room_frame.dart';
import 'package:scapematch/features/catalog/domain/room_picture.dart';
import 'package:scapematch/features/groups/domain/game_type.dart';

/// One playable room. [capacity] is the room limit, not the group size.
class EscapeRoom {
  const EscapeRoom({
    required this.id,
    required this.houseId,
    required this.name,
    required this.theme,
    required this.category,
    required this.capacity,
    required this.durationMinutes,
    required this.difficulty,
    required this.priceCents,
    this.gameType = GameTypes.escapeRoom,
    this.minimumPlayers = 2,
    this.cancelWindow = const Duration(hours: 2),
    this.accent = 0,
    this.pictures = const [],
    this.photoAssets = const [],
    this.photoUrls = const [],
    this.photoPaths = const [],
    this.verticalImagePath = '',
    this.verticalImageUrl = '',
    this.pricePublished = true,
    this.logoAsset = '',
    this.logoOnDark = false,
    this.featuredRank,
    this.rating,
  });

  final String id;
  final String houseId;
  final String name;
  final String theme;

  /// Carousel grouping. [theme] stays the short invented blurb.
  final RoomCategory category;

  /// Maximum number of players the room allows, including the creator.
  final int capacity;

  /// Mínimo para o grupo ficar pronto para reservar.
  final int minimumPlayers;

  /// Cancelar com esta antecedência, ou mais, devolve o pagamento simulado.
  final Duration cancelWindow;
  final int durationMinutes;
  final Difficulty difficulty;

  /// Preço por pessoa, em centavos. Nada é cobrado na demonstração.
  final int priceCents;

  /// Falso quando o banco não tem preço publicado. A tela esconde o valor.
  final bool pricePublished;

  /// Mesmo id de [GameTypes]. Uma sala antiga sem o campo conta como escape.
  final String gameType;

  /// Cor da agenda, em ARGB opaco. Zero usa a paleta.
  /// No banco fica só o RGB; a leitura recoloca o alfa.
  final int accent;

  /// Fotos da casa, nesta sessão. A primeira é a capa. Vazio usa o tema.
  final List<RoomPicture> pictures;

  /// Fotos oficiais já no app. A primeira é a capa. Vazio cai no tema.
  final List<String> photoAssets;

  /// Fotos que a casa subiu, em URL assinada de curta duração (bucket
  /// privado). A primeira é a capa. Vazio, ou URL que não carrega, cai no tema.
  final List<String> photoUrls;

  /// Fotos na ordem de `sort_order`, misturando `assets/` e URL assinada.
  /// Vazio: a tela segue [photoUrls] e, sem elas, [photoAssets].
  final List<String> photoPaths;

  /// Caminho da arte vertical 9:16. `assets/...` ou objeto do bucket
  /// `room-photos`. Vazio: o card do grupo usa a foto padrão.
  final String verticalImagePath;

  /// URL assinada da arte vertical, quando [verticalImagePath] é do bucket.
  /// Vazio quando o caminho é um asset local ou a sala não tem arte vertical.
  final String verticalImageUrl;

  /// Logo oficial da casa, para o detalhe da sala.
  final String logoAsset;

  /// Logo branco, feito para fundo escuro.
  final bool logoOnDark;

  /// Ordem de destaque escolhida no Admin. Nulo fica na ordem comum.
  final int? featuredRank;

  /// Média e quantidade. Nulo quando a sala ainda não tem avaliação.
  final RoomRating? rating;

  bool get hasRating => rating != null && rating!.count > 0;

  RoomPicture? get cover => pictures.isEmpty ? null : pictures.first;

  Uint8List? pictureBytes(RoomFrame frame) => cover?.bytesFor(frame);

  EscapeRoom copyWith({
    String? name,
    String? theme,
    RoomCategory? category,
    int? capacity,
    int? durationMinutes,
    Difficulty? difficulty,
    int? priceCents,
    int? minimumPlayers,
    int? accent,
    List<RoomPicture>? pictures,
    List<String>? photoUrls,
    List<String>? photoPaths,
    String? verticalImagePath,
    String? verticalImageUrl,
  }) {
    return EscapeRoom(
      id: id,
      houseId: houseId,
      name: name ?? this.name,
      theme: theme ?? this.theme,
      category: category ?? this.category,
      capacity: capacity ?? this.capacity,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      difficulty: difficulty ?? this.difficulty,
      priceCents: priceCents ?? this.priceCents,
      gameType: gameType,
      minimumPlayers: minimumPlayers ?? this.minimumPlayers,
      cancelWindow: cancelWindow,
      accent: accent ?? this.accent,
      pictures: pictures ?? this.pictures,
      photoAssets: photoAssets,
      photoUrls: photoUrls ?? this.photoUrls,
      photoPaths: photoPaths ?? this.photoPaths,
      verticalImagePath: verticalImagePath ?? this.verticalImagePath,
      verticalImageUrl: verticalImageUrl ?? this.verticalImageUrl,
      pricePublished: pricePublished,
      logoAsset: logoAsset,
      logoOnDark: logoOnDark,
      featuredRank: featuredRank,
      rating: rating,
    );
  }

  EscapeRoom withRating(RoomRating? next) {
    return EscapeRoom(
      id: id,
      houseId: houseId,
      name: name,
      theme: theme,
      category: category,
      capacity: capacity,
      durationMinutes: durationMinutes,
      difficulty: difficulty,
      priceCents: priceCents,
      gameType: gameType,
      minimumPlayers: minimumPlayers,
      cancelWindow: cancelWindow,
      accent: accent,
      pictures: pictures,
      photoAssets: photoAssets,
      photoUrls: photoUrls,
      photoPaths: photoPaths,
      verticalImagePath: verticalImagePath,
      verticalImageUrl: verticalImageUrl,
      pricePublished: pricePublished,
      logoAsset: logoAsset,
      logoOnDark: logoOnDark,
      featuredRank: featuredRank,
      rating: next,
    );
  }
}

/// Média em estrelas e quantidade de avaliações visíveis.
class RoomRating {
  const RoomRating({required this.average, required this.count});

  final double average;
  final int count;

  String get averageLabel => average.toStringAsFixed(1).replaceAll('.', ',');
}
