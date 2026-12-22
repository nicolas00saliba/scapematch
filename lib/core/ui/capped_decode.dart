import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// Teto de decode, em pixels físicos. Abaixo de uma foto de câmera.
const photoDecodeCap = 1080;

/// Largura de decode pedida por um quadro. Não passa de [photoDecodeCap].
int photoDecodeWidth(double logicalWidth, double devicePixelRatio) {
  final ratio = devicePixelRatio.isFinite && devicePixelRatio > 0
      ? devicePixelRatio
      : 1.0;
  if (!logicalWidth.isFinite || logicalWidth <= 0) return 720;
  final px = (logicalWidth * ratio).round();
  if (px < 1) return 1;
  if (px > photoDecodeCap) return photoDecodeCap;
  return px;
}

ui.TargetImageSize capTargetSize(int width, int height, int maxWidth) {
  if (width <= maxWidth || width <= 0 || height <= 0) {
    return ui.TargetImageSize(
      width: math.max(1, width),
      height: math.max(1, height),
    );
  }
  final scaled = math.max(1, (height * maxWidth / width).round());
  return ui.TargetImageSize(width: maxWidth, height: scaled);
}

/// [AssetImage] com o mesmo nome de arquivo e decode limitado.
class CappedAssetImage extends AssetImage {
  const CappedAssetImage(
    super.assetName, {
    this.maxWidth = photoDecodeCap,
    super.bundle,
    super.package,
  });

  final int maxWidth;

  @override
  ImageStreamCompleter loadImage(
    AssetBundleImageKey key,
    ImageDecoderCallback decode,
  ) {
    // Na web o tamanho alvo só entra quando a foto passa de 1080 px.
    // Acerto de Contas era a única capa de sala acima disso e o print
    // mostrou o placeholder, com o arquivo respondendo 200. A foto de
    // rede já abre sem tamanho alvo; o asset segue o mesmo caminho.
    if (kIsWeb) return super.loadImage(key, decode);
    return super.loadImage(key, (
      ui.ImmutableBuffer buffer, {
      ui.TargetImageSizeCallback? getTargetSize,
    }) {
      return decode(
        buffer,
        getTargetSize: (int width, int height) =>
            capTargetSize(width, height, maxWidth),
      );
    });
  }
}

/// [MemoryImage] com decode limitado. Os bytes continuam os mesmos.
class CappedMemoryImage extends MemoryImage {
  const CappedMemoryImage(
    super.bytes, {
    this.maxWidth = photoDecodeCap,
    super.scale,
  });

  final int maxWidth;

  @override
  ImageStreamCompleter loadImage(MemoryImage key, ImageDecoderCallback decode) {
    if (kIsWeb) return super.loadImage(key, decode);
    return super.loadImage(key, (
      ui.ImmutableBuffer buffer, {
      ui.TargetImageSizeCallback? getTargetSize,
    }) {
      return decode(
        buffer,
        getTargetSize: (int width, int height) =>
            capTargetSize(width, height, maxWidth),
      );
    });
  }
}

/// Teto do cache de imagens. O padrão do Flutter (100 MB e mil imagens)
/// compete com o resto do app em celular de entrada.
void limitImageCacheForLowMemory() {
  final cache = PaintingBinding.instance.imageCache;
  cache.maximumSize = 100;
  cache.maximumSizeBytes = 48 * 1024 * 1024;
}
