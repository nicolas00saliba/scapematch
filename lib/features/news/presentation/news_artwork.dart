import 'package:flutter/material.dart';
import 'package:scapematch/core/imaging/room_banner.dart';
import 'package:scapematch/core/imaging/stock_photo.dart';
import 'package:scapematch/core/ui/media_placeholder.dart';
import 'package:scapematch/features/news/domain/news_item.dart';
import 'package:scapematch/features/news/presentation/news_labels.dart';

/// Foto real da notícia, ou o placeholder quando não há arquivo.
///
/// O cartão e o detalhe usam este widget. Trocar a origem da imagem não
/// muda a tela que chama. O arquivo já vem perto de 800 px; [cacheWidth]
/// evita decodificar maior do que a tela precisa.
class NewsArtwork extends StatelessWidget {
  const NewsArtwork({
    super.key,
    required this.image,
    required this.category,
    required this.semanticLabel,
  });

  final String? image;
  final NewsCategory category;

  /// Texto de acessibilidade desta figura. Cada notícia manda o próprio,
  /// em geral o título.
  final String semanticLabel;

  /// Largura de decode, alinhada ao JPEG de cerca de 800 px.
  static const decodeWidth = 800;

  @override
  Widget build(BuildContext context) {
    final path = image ?? '';
    final keepFull =
        roomPhotoKeepsFullBanner(path) ||
        path == 'assets/images/venues/60minutos-news.jpg';
    final picture = Stack(
      fit: StackFit.expand,
      children: [
        if (keepFull) const ColoredBox(color: Color(0xFF000000)),
        _picture(),
        Positioned(
          left: 12,
          top: 12,
          child: NewsCategoryBadge(category: category),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final bounded =
            constraints.maxHeight.isFinite && constraints.maxWidth.isFinite;
        if (keepFull && bounded) return picture;
        return AspectRatio(aspectRatio: 16 / 9, child: picture);
      },
    );
  }

  Widget _picture() {
    final path = image;
    if (path != null &&
        (path.startsWith('https://') || path.startsWith('http://'))) {
      return Image.network(
        path,
        fit: BoxFit.cover,
        semanticLabel: semanticLabel,
        errorBuilder: (context, error, stackTrace) => _missing(),
      );
    }
    if (path != null &&
        path.startsWith('assets/') &&
        !isGenericStockAsset(path)) {
      final keepBanner =
          roomPhotoKeepsFullBanner(path) ||
          path == 'assets/images/venues/60minutos-news.jpg';
      final picture = Image.asset(
        path,
        fit: keepBanner ? BoxFit.contain : BoxFit.cover,
        cacheWidth: decodeWidth,
        semanticLabel: semanticLabel,
        errorBuilder: (context, error, stackTrace) => _missing(),
      );
      if (!keepBanner) return picture;
      return ColoredBox(color: const Color(0xFF000000), child: picture);
    }
    return _missing();
  }

  Widget _missing() {
    return MediaPlaceholder(
      kind: MediaPlaceholderKind.room,
      semanticLabel: semanticLabel,
    );
  }
}

class NewsCategoryBadge extends StatelessWidget {
  const NewsCategoryBadge({super.key, required this.category});

  final NewsCategory category;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: scheme.inverseSurface.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        newsCategoryLabel(category),
        style: TextStyle(
          color: scheme.onInverseSurface,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }
}
