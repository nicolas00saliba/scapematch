import 'package:scapematch/core/imaging/room_banner.dart';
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

/// Foto inteira em pé → corte horizontal do cartão e da miniatura deitada.
///
/// O perfil mostra o arquivo em pé. Cartão, casa e faixa do grupo usam o corte.
const roomLandscapePhotoAssets = <String, String>{
  'assets/demo/parceiros/verticais/ninja-sayonara-karen-vertical.jpg':
      'assets/demo/parceiros/ninja/sayonara-karen.jpg',
  'assets/demo/parceiros/verticais/ninja-incriminados-pela-yakuza-vertical.jpg':
      'assets/demo/parceiros/ninja/yakuza-horizontal.jpg',
  'assets/demo/parceiros/verticais/ninja-missao-ninja-vertical.jpg':
      'assets/demo/parceiros/ninja/missao-ninja-horizontal.jpg',
};

/// Proporção das fotos 1080×1920 do André.
const roomPortraitAspect = 1080 / 1920;

/// Verdadeiro quando [asset] é a foto em pé que o perfil mostra inteira.
bool roomPhotoIsFullPortrait(String asset) {
  final real = realPhotoAsset(asset);
  return roomLandscapePhotoAssets.containsKey(real) ||
      roomPhotoIsSixtyMinutosPoster(real);
}

/// Proporção da moldura em pé. O pôster da 60 Minutos usa a medida do arquivo.
double roomFullPortraitAspect(String asset) {
  final real = realPhotoAsset(asset);
  return sixtyMinutosPosterAspect[real] ?? roomPortraitAspect;
}

/// Corte horizontal da foto em pé. Outro arquivo volta igual.
String roomLandscapeAsset(String asset) {
  final real = realPhotoAsset(asset);
  if (real.isEmpty) return real;
  return roomLandscapePhotoAssets[real] ?? real;
}

/// Foto da moldura. No desktop usa a capa larga, se ela existir.
/// Foto em pé vira o corte horizontal, para a moldura deitada não cortar letreiro.
String roomFramedAsset(String asset, {required bool wide}) {
  final real = realPhotoAsset(asset);
  if (real.isEmpty) return real;
  final framed = wide ? (roomWidePhotoAssets[real] ?? real) : real;
  return roomLandscapeAsset(framed);
}

/// Caminhos da sala na ordem de exibição.
///
/// [EscapeRoom.photoPaths] guarda a ordem do banco, inclusive quando a sala
/// mistura arquivo local e URL. Sem essa lista, URL da casa ganha do arquivo,
/// como nas salas que só têm foto enviada.
List<String> roomPhotoSources(EscapeRoom room) {
  if (room.photoPaths.isNotEmpty) {
    return [
      for (final path in room.photoPaths)
        if (path.isNotEmpty) path,
    ];
  }
  if (room.photoUrls.isNotEmpty) return room.photoUrls;
  return [
    for (final asset in room.photoAssets)
      if (realPhotoAsset(asset).isNotEmpty) realPhotoAsset(asset),
  ];
}

/// Capa da sala. Só arquivo real. Sem isso, vazio.
String roomCoverAsset(EscapeRoom room) {
  for (final path in roomPhotoSources(room)) {
    if (path.startsWith('https://')) {
      if (room.photoPaths.isNotEmpty) return '';
      continue;
    }
    final real = realPhotoAsset(path);
    if (real.isNotEmpty) return real;
  }
  return '';
}

/// Capa que a casa subiu, em URL assinada. Vazio quando não há foto dela.
String roomCoverUrl(EscapeRoom room) {
  final sources = roomPhotoSources(room);
  if (room.photoPaths.isNotEmpty) {
    if (sources.isEmpty) return '';
    final first = sources.first;
    return first.startsWith('https://') ? first : '';
  }
  return room.photoUrls.isEmpty ? '' : room.photoUrls.first;
}

/// Faixa de fotos da sala. Só arquivos reais. Sem eles, a lista fica vazia.
///
/// [fullPortrait] deixa a foto em pé inteira, para o perfil. Sem isso, a
/// moldura deitada recebe o corte horizontal.
List<String> roomPhotoGallery(
  EscapeRoom room, {
  bool wide = false,
  bool fullPortrait = false,
}) {
  return [
    for (final path in roomPhotoSources(room))
      if (!path.startsWith('https://') && realPhotoAsset(path).isNotEmpty)
        fullPortrait && roomPhotoIsFullPortrait(path)
            ? realPhotoAsset(path)
            : roomFramedAsset(path, wide: wide),
  ];
}

/// O tema não tem mais JPEG de banco. O valor vazio evita capa genérica.
String roomCategoryImage(RoomCategory category) => '';
