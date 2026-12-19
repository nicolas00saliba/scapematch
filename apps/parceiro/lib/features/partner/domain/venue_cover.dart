import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Capa da casa: 16:9, no mínimo 960×540, JPEG até 10 MB.
const venueCoverMinWidth = 960;
const venueCoverMinHeight = 540;
const venueCoverMaxBytes = 10 * 1024 * 1024;
const venueCoverMinAspect = 1.55;
const venueCoverMaxAspect = 1.95;

const venueCoverAspectMessage =
    'A capa precisa ser horizontal, perto de 16:9 (como 1280×720).';
const venueCoverSizeMessage = 'A capa precisa ter pelo menos 960×540 pixels.';
const venueCoverBytesMessage = 'A capa pode ter no máximo 10 MB.';
const venueCoverReadMessage =
    'Não consegui abrir esta imagem. Tente um JPG ou PNG.';

/// Recado quando a capa não serve. Nulo quando está ok.
String? validateVenueCoverJpeg(Uint8List bytes) {
  if (bytes.isEmpty) return venueCoverReadMessage;
  if (bytes.length > venueCoverMaxBytes) return venueCoverBytesMessage;
  final decoded = img.decodeImage(bytes);
  if (decoded == null || decoded.width < 1 || decoded.height < 1) {
    return venueCoverReadMessage;
  }
  final aspect = decoded.width / decoded.height;
  if (aspect < venueCoverMinAspect || aspect > venueCoverMaxAspect) {
    return venueCoverAspectMessage;
  }
  if (decoded.width < venueCoverMinWidth ||
      decoded.height < venueCoverMinHeight) {
    return venueCoverSizeMessage;
  }
  return null;
}
