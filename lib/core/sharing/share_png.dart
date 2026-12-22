import 'dart:typed_data';

import 'share_png_stub.dart' if (dart.library.html) 'share_png_web.dart';

/// Manda o PNG do convite. Na web tenta o compartilhamento e, se o
/// navegador não aceitar arquivo, baixa. No teste devolve o que o
/// aparelho conseguir; sem folha, devolve falso.
Future<bool> sharePng({
  required String filename,
  required Uint8List bytes,
}) {
  return sharePngImpl(filename: filename, bytes: bytes);
}
