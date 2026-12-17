import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

const invitePngFilename = 'escapematch-convite.png';

/// Lê o cartão e entrega os bytes. O botão e o teste usam o mesmo caminho.
Future<bool> publishInvitePng({
  required GlobalKey key,
  required Future<bool> Function(Uint8List bytes, String filename) deliver,
}) async {
  final bytes = await captureRepaintPng(key);
  if (bytes == null || bytes.length < 8) return false;
  return deliver(bytes, invitePngFilename);
}

/// PNG do cartão que já está na tela. O boundary precisa ter tamanho.
Future<Uint8List?> captureRepaintPng(
  GlobalKey key, {
  double pixelRatio = 3,
}) async {
  final boundary = key.currentContext?.findRenderObject();
  if (boundary is! RenderRepaintBoundary || boundary.size.isEmpty) {
    return null;
  }
  final image = await boundary.toImage(pixelRatio: pixelRatio);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return null;
    return data.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}
