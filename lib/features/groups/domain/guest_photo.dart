import 'dart:typed_data';

/// Foto opcional do convidado. Só JPEG, PNG ou WebP, até 2 MB.
class GuestPhoto {
  const GuestPhoto({required this.bytes, required this.contentType});

  final Uint8List bytes;
  final String contentType;

  String get extension => switch (contentType) {
    'image/jpeg' => 'jpg',
    'image/png' => 'png',
    'image/webp' => 'webp',
    _ => '',
  };
}

const guestPhotoMaxBytes = 2 * 1024 * 1024;

/// Nulo quando os bytes não são uma imagem aceita ou passam de 2 MB.
GuestPhoto? guestPhotoFromBytes(Uint8List bytes) {
  if (bytes.isEmpty || bytes.length > guestPhotoMaxBytes) return null;
  final type = _contentType(bytes);
  if (type == null) return null;
  return GuestPhoto(bytes: bytes, contentType: type);
}

String? _contentType(Uint8List bytes) {
  if (bytes.length >= 3 &&
      bytes[0] == 0xff &&
      bytes[1] == 0xd8 &&
      bytes[2] == 0xff) {
    return 'image/jpeg';
  }
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4e &&
      bytes[3] == 0x47) {
    return 'image/png';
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
    return 'image/webp';
  }
  return null;
}
