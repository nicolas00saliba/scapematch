import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Teto do arquivo enviado ao bucket `avatars`.
const profilePhotoMaxBytes = 5 * 1024 * 1024;

/// Acima disto nem tentamos decodificar.
const profilePhotoInputCap = 20 * 1024 * 1024;

/// Maior lado da foto salva.
const profilePhotoMaxSide = 1600;

/// Foto que não é JPG, PNG ou WebP, ou que não cabe depois de comprimir.
class ProfilePhotoException implements Exception {
  const ProfilePhotoException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// URL pública com cache-buster. O arquivo no bucket continua `avatar.jpg`.
String profileAvatarUrl({
  required String supabaseUrl,
  required String userId,
  required int version,
}) {
  final base = supabaseUrl.endsWith('/')
      ? supabaseUrl.substring(0, supabaseUrl.length - 1)
      : supabaseUrl;
  return '$base/storage/v1/object/public/avatars/$userId/avatar.jpg?v=$version';
}

/// JPG, PNG ou WebP pelos primeiros bytes. O resto é recusado.
bool looksLikeProfilePhoto(Uint8List bytes) {
  if (bytes.length >= 3 && bytes[0] == 0xFF && bytes[1] == 0xD8) return true;
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return true;
  }
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return true;
  }
  return false;
}

/// Redimensiona e devolve JPEG sem EXIF, no máximo [profilePhotoMaxBytes].
Uint8List prepareProfilePhoto(Uint8List bytes) {
  if (bytes.isEmpty || !looksLikeProfilePhoto(bytes)) {
    throw const ProfilePhotoException(
      'Use uma foto JPG, PNG ou WebP.',
    );
  }
  if (bytes.length > profilePhotoInputCap) {
    throw const ProfilePhotoException(
      'Esta foto é grande demais. Escolha uma de até 5 MB.',
    );
  }
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw const ProfilePhotoException(
      'Não consegui abrir esta foto. Tente uma foto JPG, PNG ou WebP.',
    );
  }
  final oriented = img.bakeOrientation(decoded);
  var side = profilePhotoMaxSide;
  var quality = 85;
  Uint8List? jpeg;
  while (side >= 320 && quality >= 50) {
    final fitted = _fit(oriented, side);
    jpeg = Uint8List.fromList(img.encodeJpg(fitted, quality: quality));
    if (jpeg.length <= profilePhotoMaxBytes) return jpeg;
    if (quality > 60) {
      quality -= 10;
    } else {
      side = (side * 0.75).round();
      quality = 80;
    }
  }
  if (jpeg != null && jpeg.length <= profilePhotoMaxBytes) return jpeg;
  throw const ProfilePhotoException(
    'Esta foto é grande demais. Escolha uma de até 5 MB.',
  );
}

img.Image _fit(img.Image source, int maxSide) {
  final longest = source.width > source.height ? source.width : source.height;
  if (longest <= maxSide) return source;
  if (source.width >= source.height) {
    return img.copyResize(
      source,
      width: maxSide,
      interpolation: img.Interpolation.linear,
    );
  }
  return img.copyResize(
    source,
    height: maxSide,
    interpolation: img.Interpolation.linear,
  );
}
