import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Abre a foto com o decodificador do pacote. Nulo quando o arquivo não abre.
Future<img.Image?> decodeProfileImage(Uint8List bytes) async {
  return decodeProfileImageBytes(bytes);
}

img.Image? decodeProfileImageBytes(Uint8List bytes) {
  final previous = img.Decoder.defaultMaxPixels;
  img.Decoder.defaultMaxPixels = 50000000;
  try {
    return img.decodeImage(bytes, frame: 0);
  } on Object {
    return null;
  } finally {
    img.Decoder.defaultMaxPixels = previous;
  }
}
