import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:scapematch/core/imaging/avatar_crop.dart';
import 'package:scapematch/core/imaging/face_box.dart';
import 'package:scapematch/core/imaging/face_detect.dart';
import 'package:scapematch/features/account/data/profile_photo_decode.dart';

/// Teto do arquivo enviado ao bucket `avatars`.
const profilePhotoMaxBytes = 5 * 1024 * 1024;

/// Teto do arquivo bruto escolhido. A foto comum de celular cabe aqui.
const profilePhotoInputCap = 25 * 1024 * 1024;

/// Lado do JPEG gravado em `{uid}/<nome aleatório>.jpg`.
const profilePhotoSide = 512;

/// Alvo do JPEG depois do recorte. Sempre bem abaixo do teto do bucket.
const profilePhotoTargetBytes = 280 * 1024;

/// Foto que o app não conseguiu abrir ou adaptar.
class ProfilePhotoException implements Exception {
  const ProfilePhotoException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Abre a foto, enquadra o rosto e devolve JPEG 512×512 sem EXIF.
Future<Uint8List> prepareProfilePhoto(
  Uint8List bytes, {
  Future<List<FaceBox>> Function(img.Image image)? detectFaces,
}) async {
  if (bytes.isEmpty) {
    throw const ProfilePhotoException(
      'Não consegui ler esta foto. Tente outra.',
    );
  }
  if (bytes.length > profilePhotoInputCap) {
    throw const ProfilePhotoException(
      'Esta foto passa de 25 MB. Escolha um arquivo menor.',
    );
  }
  final decoded = await decodeProfileImage(bytes);
  if (decoded == null || decoded.width < 1 || decoded.height < 1) {
    throw const ProfilePhotoException(
      'Não consegui abrir esta foto. Tente outra imagem.',
    );
  }
  final oriented = img.bakeOrientation(decoded);
  List<FaceBox> faces = const [];
  try {
    faces = await (detectFaces ?? detectProfileFaces)(oriented);
  } on Object {
    faces = const [];
  }
  final crop = avatarCropRect(
    width: oriented.width,
    height: oriented.height,
    faces: faces,
  );
  final square = img.copyCrop(
    oriented,
    x: crop.left,
    y: crop.top,
    width: crop.side,
    height: crop.side,
  );
  final sized = square.width == profilePhotoSide
      ? square
      : img.copyResize(
          square,
          width: profilePhotoSide,
          height: profilePhotoSide,
          interpolation: img.Interpolation.average,
        );
  sized.exif = img.ExifData();
  return _jpegUnder(sized);
}

Uint8List _jpegUnder(img.Image image) {
  var quality = 86;
  var jpeg = Uint8List.fromList(img.encodeJpg(image, quality: quality));
  while (jpeg.length > profilePhotoTargetBytes && quality > 58) {
    quality -= 8;
    jpeg = Uint8List.fromList(img.encodeJpg(image, quality: quality));
  }
  if (jpeg.length <= profilePhotoMaxBytes) return jpeg;
  throw const ProfilePhotoException(
    'Não consegui adaptar esta foto. Tente outra.',
  );
}
