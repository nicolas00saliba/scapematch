import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:scapematch/core/imaging/room_banner.dart';
import 'package:scapematch/core/imaging/stock_photo.dart';
import 'package:scapematch/core/ui/capped_decode.dart';
import 'package:scapematch/core/ui/capped_network.dart';
import 'package:scapematch/core/ui/media_placeholder.dart';

export 'package:scapematch/core/ui/capped_decode.dart'
    show limitImageCacheForLowMemory, photoDecodeCap, photoDecodeWidth;

/// Foto local ou da rede. Sem arquivo real, ou se a rede falha, o placeholder.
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
    this.placeholder = MediaPlaceholderKind.room,
    this.assetPackage,
  });

  /// Foto local de verdade. Stock de tema é ignorado.
  /// Com [url], a rede falha para o placeholder, não para este arquivo.
  final String asset;

  /// Foto na rede. Perde para [bytes] e ganha do arquivo local.
  /// Se falhar, fica o placeholder. Não usa foto de tema como reserva.
  final String url;

  /// Foto da sessão, já encaixada. Tem prioridade sobre [asset].
  final Uint8List? bytes;
  final String? semanticLabel;
  final BoxFit fit;
  final Alignment alignment;

  /// [FilterQuality.low] é o padrão do [Image] e o que o celular já usa.
  /// O site pede [FilterQuality.medium] ao reduzir uma foto grande.
  final FilterQuality filterQuality;

  /// Ícone do espaço vazio: sala, casa ou turma.
  final MediaPlaceholderKind placeholder;

  /// Pacote Flutter do [asset], quando a foto vem de outro app.
  final String? assetPackage;

  String get _localAsset => realPhotoAsset(asset);

  /// Caminho `assets/` em [url] conta como arquivo local. Sem isso, a capa
  /// da sala parceira cai no placeholder quando o repositório mistura os dois.
  String get _resolvedLocal {
    if (_localAsset.isNotEmpty) return _localAsset;
    if (url.startsWith('assets/')) return realPhotoAsset(url);
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final memory = bytes;
    final local = _resolvedLocal;
    final keepBanner = roomPhotoKeepsFullBanner(local);
    final resolvedFit = keepBanner ? BoxFit.contain : fit;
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
          return _framed(child, frame, wasSynchronouslyLoaded);
        },
        errorBuilder: (context, error, stackTrace) => _missing(),
      );
    } else if (url.startsWith('https://')) {
      image = Image(
        image: cappedNetworkImage(url),
        fit: resolvedFit,
        alignment: alignment,
        filterQuality: filterQuality,
        gaplessPlayback: true,
        semanticLabel: semanticLabel,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          return _framed(
            child,
            frame,
            wasSynchronouslyLoaded,
            keepBanner: keepBanner,
          );
        },
        errorBuilder: (context, error, stackTrace) => _missing(),
      );
    } else if (local.isNotEmpty) {
      image = Image(
        image: CappedAssetImage(local, package: assetPackage),
        fit: resolvedFit,
        alignment: alignment,
        filterQuality: filterQuality,
        gaplessPlayback: true,
        semanticLabel: semanticLabel,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          return _framed(
            child,
            frame,
            wasSynchronouslyLoaded,
            keepBanner: keepBanner,
          );
        },
        errorBuilder: (context, error, stackTrace) => _missing(),
      );
    } else {
      image = _missing();
    }
    return RepaintBoundary(child: image);
  }

  Widget _missing() {
    return MediaPlaceholder(kind: placeholder, semanticLabel: semanticLabel);
  }

  Widget _framed(
    Widget child,
    int? frame,
    bool wasSynchronouslyLoaded, {
    bool keepBanner = false,
  }) {
    final ready = wasSynchronouslyLoaded || frame != null;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (!ready || !keepBanner) _missing(),
        if (ready && keepBanner) const ColoredBox(color: Color(0xFF000000)),
        if (ready) child,
      ],
    );
  }
}
