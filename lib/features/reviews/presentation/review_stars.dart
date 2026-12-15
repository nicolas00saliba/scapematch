import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';

/// Cinco estrelas, com meia estrela no 0,5 mais próximo.
class ReviewStars extends StatelessWidget {
  const ReviewStars({super.key, required this.average, this.size = 22});

  final double average;
  final double size;

  @override
  Widget build(BuildContext context) {
    final stars = starRow(average);
    final color = Theme.of(context).colorScheme.secondary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final star in stars)
          Icon(
            switch (star) {
              StarFill.full => Icons.star,
              StarFill.half => Icons.star_half,
              StarFill.empty => Icons.star_border,
            },
            size: size,
            color: color,
          ),
      ],
    );
  }
}

/// Nota geral em estrelas e número, com uma casa decimal.
class ReviewOverallLine extends StatelessWidget {
  const ReviewOverallLine({
    super.key,
    required this.average,
    this.count,
    this.starKey,
  });

  final double average;
  final int? count;
  final Key? starKey;

  @override
  Widget build(BuildContext context) {
    final number = average.toStringAsFixed(1).replaceAll('.', ',');
    final suffix = count == null
        ? ''
        : ' · $count ${count == 1 ? 'avaliação' : 'avaliações'}';
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        ReviewStars(key: starKey, average: average),
        Text(
          '$number$suffix',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

/// Estrelas e a contagem, para o cartão e a lista da casa.
class RoomRatingChip extends StatelessWidget {
  const RoomRatingChip({
    super.key,
    required this.rating,
    this.size = 16,
  });

  final RoomRating rating;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count = rating.count;
    final noun = count == 1 ? 'avaliação' : 'avaliações';
    return Semantics(
      label: '${rating.averageLabel} de 5, $count $noun',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ReviewStars(average: rating.average, size: size),
          const SizedBox(width: 6),
          Text(
            '${rating.averageLabel} · $count',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
