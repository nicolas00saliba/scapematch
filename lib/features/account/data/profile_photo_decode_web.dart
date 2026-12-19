import 'dart:js_interop';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:scapematch/features/account/data/profile_photo_decode_io.dart';
import 'package:web/web.dart';

/// Tenta o pacote e, se o navegador abrir o formato (HEIC no Safari, por
/// exemplo), lê os pixels pelo canvas.
Future<img.Image?> decodeProfileImage(Uint8List bytes) async {
  final decoded = decodeProfileImageBytes(bytes);
  if (decoded != null) return decoded;
  return _decodeWithBrowser(bytes);
}

Future<img.Image?> _decodeWithBrowser(Uint8List bytes) async {
  try {
    final blob = Blob([bytes.toJS].toJS);
    final bitmap = await window.createImageBitmap(blob).toDart;
    final width = bitmap.width;
    final height = bitmap.height;
    if (width < 1 || height < 1 || width * height > 50000000) {
      bitmap.close();
      return null;
    }
    final canvas = HTMLCanvasElement()
      ..width = width
      ..height = height;
    final ctx = canvas.context2D;
    ctx.drawImage(bitmap, 0, 0);
    bitmap.close();
    final pixels = ctx.getImageData(0, 0, width, height).data.toDart;
    final image = img.Image(width: width, height: height, numChannels: 4);
    var i = 0;
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        image.setPixelRgba(
          x,
          y,
          pixels[i],
          pixels[i + 1],
          pixels[i + 2],
          pixels[i + 3],
        );
        i += 4;
      }
    }
    return image;
  } on Object {
    return null;
  }
}
