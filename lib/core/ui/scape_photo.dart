import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:scapematch/core/ui/capped_decode.dart';
import 'package:scapematch/core/ui/capped_network.dart';

export 'package:scapematch/core/ui/capped_decode.dart'
    show limitImageCacheForLowMemory, photoDecodeCap, photoDecodeWidth;

/// Foto local. Enquanto o arquivo não entra, fica um bloco de cor.
class ScapePhoto extends StatelessWidget {
  const ScapePhoto({
    super.key,
    this.asset = '',
    this.url = '',
    this.bytes,
    this.semanticLabel,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.filterQuality = FilterQuality.low,
  });

  /// Foto do app. Com [url], é a imagem de reserva se a URL não carregar.
  final String asset;

  /// Foto na rede (URL assinada do bucket privado). Perde para [bytes] e
  /// ganha de [asset]. Se vencer ou falhar, mostra [asset], ou o bloco de cor.
  final String url;

  /// Foto da sessão, já encaixada. Tem prioridade sobre [asset].
  final Uint8List? bytes;
  final String? semanticLabel;
  final BoxFit fit;
  final Alignment alignment;

  /// [FilterQuality.low] é o padrão do [Image] e o que o celular já usa.
  /// O site pede [FilterQuality.medium] ao reduzir uma foto grande.
  final FilterQuality filterQuality;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final memory = bytes;
    final Widget image;
    if (memory != null && memory.isNotEmpty) {
      image = Image(
        image: CappedMemoryImage(memory),
        fit: fit,
        alignment: alignment,
        filterQuality: filterQuality,
        gaplessPlayback: true,
        semanticLabel: semanticLabel,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          return _framed(scheme, child, frame, wasSynchronouslyLoaded);
        },
        errorBuilder: (context, error, stackTrace) {
          return _PhotoPlaceholder(color: scheme.primaryContainer);
        },
      );
    } else if (url.startsWith('https://')) {
      image = Image(
        image: cappedNetworkImage(url),
        fit: fit,
        alignment: alignment,
        filterQuality: filterQuality,
        gaplessPlayback: true,
        semanticLabel: semanticLabel,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          return _framed(scheme, child, frame, wasSynchronouslyLoaded);
        },
        errorBuilder: (context, error, stackTrace) => _fallback(scheme),
      );
    } else {
      image = Image(
        image: CappedAssetImage(asset),
        fit: fit,
        alignment: alignment,
        filterQuality: filterQuality,
        gaplessPlayback: true,
        semanticLabel: semanticLabel,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          return _framed(scheme, child, frame, wasSynchronouslyLoaded);
        },
        errorBuilder: (context, error, stackTrace) {
          return _PhotoPlaceholder(color: scheme.primaryContainer);
        },
      );
    }
    return RepaintBoundary(child: image);
  }

  /// Foto de reserva quando a URL falha: o arquivo do app, se houver.
  Widget _fallback(ColorScheme scheme) {
    if (asset.isEmpty) return _PhotoPlaceholder(color: scheme.primaryContainer);
    return Image(
      image: CappedAssetImage(asset),
      fit: fit,
      alignment: alignment,
      filterQuality: filterQuality,
      semanticLabel: semanticLabel,
      errorBuilder: (context, error, stackTrace) {
        return _PhotoPlaceholder(color: scheme.primaryContainer);
      },
    );
  }

  Widget _framed(
    ColorScheme scheme,
    Widget child,
    int? frame,
    bool wasSynchronouslyLoaded,
  ) {
    final ready = wasSynchronouslyLoaded || frame != null;
    return Stack(
      fit: StackFit.expand,
      children: [
        _PhotoPlaceholder(color: scheme.primaryContainer),
        if (ready) child,
      ],
    );
  }
}

class _PhotoPlaceholder extends StatelessWidget {
  const _PhotoPlaceholder({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color, scheme.secondaryContainer],
        ),
      ),
    );
  }
}
