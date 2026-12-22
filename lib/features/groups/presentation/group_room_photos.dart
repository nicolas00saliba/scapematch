import 'package:scapematch/core/imaging/stock_photo.dart';
import 'package:scapematch/features/catalog/presentation/room_labels.dart';
import 'package:scapematch/features/groups/domain/group.dart';

/// Uma foto da sala no grupo: arquivo local ou URL assinada.
typedef GroupRoomPhoto = ({String asset, String url});

/// Capa do card de grupo: arte vertical quando existe, senão a foto padrão.
({String asset, String url}) groupCardCover(Group group) {
  final verticalAsset = realPhotoAsset(group.verticalImagePath);
  if (verticalAsset.isNotEmpty) {
    return (asset: verticalAsset, url: '');
  }
  if (group.verticalImageUrl.startsWith('https://')) {
    return (asset: '', url: group.verticalImageUrl);
  }
  final verticalFromUrl = realPhotoAsset(group.verticalImageUrl);
  if (verticalFromUrl.isNotEmpty) {
    return (asset: verticalFromUrl, url: '');
  }
  return (
    asset: roomLandscapeAsset(groupCoverAsset(group)),
    url: group.coverUrl,
  );
}

/// Capa local da sala. Prefere [Group.coverAsset], depois [Group.photoAssets].
/// Com [Group.photoPaths], só o primeiro caminho vale: URL na frente não
/// deixa um asset posterior virar capa.
String groupCoverAsset(Group group) {
  if (group.photoPaths.isNotEmpty) {
    final first = group.photoPaths.first;
    if (first.startsWith('https://')) return '';
    return roomLandscapeAsset(first);
  }
  final cover = realPhotoAsset(group.coverAsset);
  if (cover.isNotEmpty) return cover;
  for (final asset in group.photoAssets) {
    final real = realPhotoAsset(asset);
    if (real.isNotEmpty) return real;
  }
  for (final path in group.photoUrls) {
    final real = realPhotoAsset(path);
    if (real.isNotEmpty) return real;
  }
  return '';
}

/// Fotos da sala para a faixa e o pino.
///
/// URL `https://` vem primeiro, como a capa da casa. Arquivo `assets/` entra
/// em seguida, sem descartar um lado quando o outro existe. Caminho `assets/`
/// que tenha caído em [Group.photoUrls] conta como arquivo local.
List<GroupRoomPhoto> groupRoomPhotos(Group group) {
  final shots = <GroupRoomPhoto>[];
  final seen = <String>{};

  void addAsset(String path) {
    final real = realPhotoAsset(path);
    if (real.isEmpty || !seen.add(real)) return;
    shots.add((asset: roomLandscapeAsset(real), url: ''));
  }

  void addUrl(String url) {
    if (!url.startsWith('https://') || !seen.add(url)) return;
    shots.add((asset: '', url: url));
  }

  if (group.photoPaths.isNotEmpty) {
    for (final path in group.photoPaths) {
      if (path.startsWith('assets/')) {
        addAsset(path);
      } else {
        addUrl(path);
      }
    }
  } else {
    for (final path in group.photoUrls) {
      if (path.startsWith('assets/')) {
        addAsset(path);
      } else {
        addUrl(path);
      }
    }
    for (final asset in group.photoAssets) {
      addAsset(asset);
    }
  }
  if (shots.isEmpty) {
    addAsset(group.coverAsset);
    addUrl(group.coverUrl);
  }
  return shots;
}
