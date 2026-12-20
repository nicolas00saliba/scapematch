import 'package:scapematch/core/imaging/stock_photo.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/features/catalog/domain/room_category.dart';

/// Nome do carrossel. O tema não tem mais foto genérica.
String roomCategoryLabel(RoomCategory category) {
  return switch (category) {
    RoomCategory.terror => 'Terror',
    RoomCategory.mystery => 'Mistério',
    RoomCategory.adventure => 'Aventura',
    RoomCategory.scienceFiction => 'Sci-fi',
    RoomCategory.steampunk => 'Steampunk',
    RoomCategory.egypt => 'Egito',
  };
}

/// Tag compartilhada pelo cartão e pela capa da sala, para o voo Hero.
String roomHeroTag(String roomId) => 'room-cover-$roomId';

/// Tema da capa, quando a foto ainda é a de um carrossel antigo. Nulo agora:
/// o tema não aponta mais para um JPEG genérico.
RoomCategory? categoryForCover(String cover) {
  if (cover.isEmpty || isGenericStockAsset(cover)) return null;
  for (final category in RoomCategory.values) {
    final image = roomCategoryImage(category);
    if (image.isNotEmpty && image == cover) return category;
  }
  return null;
}

/// Galeria de tema. Vazia: sala sem foto própria usa o placeholder.
List<String> roomGallery(RoomCategory _) => const [];

/// Capa larga da moldura horizontal, quando a sala tem um arquivo à parte.
///
/// O banco continua apontando para a foto do celular. O desktop troca pelo
/// arquivo `-wide` ao lado, sem coluna nova.
const roomWidePhotoAssets = <String, String>{
  'assets/demo/parceiros/puzzle/acerto.jpg':
      'assets/demo/parceiros/puzzle/acerto-wide.jpg',
  'assets/demo/parceiros/puzzle/operacao-russia.jpg':
      'assets/demo/parceiros/puzzle/operacao-russia-wide.jpg',
};

/// Foto da moldura. No desktop usa a capa larga, se ela existir.
String roomFramedAsset(String asset, {required bool wide}) {
  final real = realPhotoAsset(asset);
  if (real.isEmpty || !wide) return real;
  return roomWidePhotoAssets[real] ?? real;
}

/// Capa da sala. Só arquivo real. Sem isso, vazio.
String roomCoverAsset(EscapeRoom room) {
  for (final asset in room.photoAssets) {
    final real = realPhotoAsset(asset);
    if (real.isNotEmpty) return real;
  }
  return '';
}

/// Capa que a casa subiu, em URL assinada. Vazio quando não há foto dela.
String roomCoverUrl(EscapeRoom room) {
  return room.photoUrls.isEmpty ? '' : room.photoUrls.first;
}

/// Faixa de fotos da sala. Só arquivos reais. Sem eles, a lista fica vazia.
List<String> roomPhotoGallery(EscapeRoom room, {bool wide = false}) {
  return [
    for (final asset in room.photoAssets)
      if (realPhotoAsset(asset).isNotEmpty) roomFramedAsset(asset, wide: wide),
  ];
}

/// O tema não tem mais JPEG de banco. O valor vazio evita capa genérica.
String roomCategoryImage(RoomCategory category) => '';
