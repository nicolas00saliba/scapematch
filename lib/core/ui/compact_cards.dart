import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Largura de um cartão compacto na grade. Não cresce com a coluna.
const compactCardWidth = 280.0;

/// Cartões de largura fixa, alinhados à esquerda.
///
/// Um único item não estica até 100% da faixa. Se a coluna for mais
/// estreita que [cardWidth], o cartão acompanha a coluna.
class CompactCardGrid extends StatelessWidget {
  const CompactCardGrid({
    super.key,
    required this.children,
    this.cardWidth = compactCardWidth,
    this.gap = 12,
  });

  final List<Widget> children;
  final double cardWidth;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = constraints.maxWidth;
        final width = !viewport.isFinite
            ? cardWidth
            : math.min(cardWidth, math.max(1.0, viewport));
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          alignment: WrapAlignment.start,
          crossAxisAlignment: WrapCrossAlignment.start,
          children: [
            for (final child in children) SizedBox(width: width, child: child),
          ],
        );
      },
    );
  }
}
