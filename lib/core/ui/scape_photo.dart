import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:scapematch/core/ui/motion.dart';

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
    final memory = bytes;
    final Widget image;
    if (memory != null && memory.isNotEmpty) {
      image = Image.memory(
        memory,
        fit: fit,
        alignment: alignment,
        filterQuality: filterQuality,
        gaplessPlayback: true,
        semanticLabel: semanticLabel,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          return _framed(child, frame, wasSynchronouslyLoaded);
        },
        errorBuilder: (context, error, stackTrace) {
          return const _PhotoPlaceholder();
        },
      );
    } else if (url.startsWith('https://')) {
      image = Image.network(
        url,
        fit: fit,
        alignment: alignment,
        filterQuality: filterQuality,
        gaplessPlayback: true,
        semanticLabel: semanticLabel,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          return _framed(child, frame, wasSynchronouslyLoaded);
        },
        errorBuilder: (context, error, stackTrace) => _fallback(),
      );
    } else {
      image = Image.asset(
        asset,
        fit: fit,
        alignment: alignment,
        filterQuality: filterQuality,
        gaplessPlayback: true,
        semanticLabel: semanticLabel,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          return _framed(child, frame, wasSynchronouslyLoaded);
        },
        errorBuilder: (context, error, stackTrace) {
          return const _PhotoPlaceholder();
        },
      );
    }
    return RepaintBoundary(child: image);
  }

  /// Foto de reserva quando a URL falha: o arquivo do app, se houver.
  Widget _fallback() {
    if (asset.isEmpty) return const _PhotoPlaceholder();
    return Image.asset(
      asset,
      fit: fit,
      alignment: alignment,
      filterQuality: filterQuality,
      semanticLabel: semanticLabel,
      errorBuilder: (context, error, stackTrace) {
        return const _PhotoPlaceholder();
      },
    );
  }

  Widget _framed(Widget child, int? frame, bool wasSynchronouslyLoaded) {
    final ready = wasSynchronouslyLoaded || frame != null;
    if (ready) return child;
    return const _PhotoPlaceholder();
  }
}

class _PhotoPlaceholder extends StatefulWidget {
  const _PhotoPlaceholder();

  @override
  State<_PhotoPlaceholder> createState() => _PhotoPlaceholderState();
}

class _PhotoPlaceholderState extends State<_PhotoPlaceholder>
    with SingleTickerProviderStateMixin {
  static const _base = Color(0xFFE3F1EE);
  static const _door = Color(0xFF0F4F4A);

  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!scapeAnimationsEnabled(context)) {
      _controller.value = 1;
      return;
    }
    if (_controller.status == AnimationStatus.dismissed) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final slide = _controller.value * 2 - 1;
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(slide - 1, 0),
              end: Alignment(slide + 1, 0),
              colors: const [_base, Color(0xFFF7FBFA), _base],
            ),
          ),
          child: child,
        );
      },
      child: const Center(
        child: Icon(Icons.meeting_room_outlined, size: 24, color: _door),
      ),
    );
  }
}
