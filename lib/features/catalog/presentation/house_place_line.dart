import 'package:flutter/material.dart';
import 'package:scapematch/core/ui/scape_logo.dart';
import 'package:scapematch/features/catalog/domain/house_listing.dart';

/// Altura do símbolo oficial ao lado da cidade.
const housePlaceLogoSize = 16.0;

/// Cidade em destaque, bairro menor, com o símbolo oficial à esquerda.
class HousePlaceLine extends StatelessWidget {
  const HousePlaceLine({
    super.key,
    required this.city,
    required this.neighborhood,
  });

  final String city;
  final String neighborhood;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = housePlaceText(city: city, neighborhood: neighborhood);
    if (label.isEmpty) return const SizedBox.shrink();
    final place = city.trim();
    final area = neighborhood.trim();
    final lead = place.isEmpty ? area : place;
    final tail = place.isNotEmpty && area.isNotEmpty ? ' · $area' : '';
    return Row(
      children: [
        const ExcludeSemantics(
          child: ScapeLogo(
            variant: ScapeLogoVariant.mark,
            height: housePlaceLogoSize,
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: lead, style: housePlaceCityStyle(theme)),
                if (tail.isNotEmpty)
                  TextSpan(
                    text: tail,
                    style: housePlaceNeighborhoodStyle(theme),
                  ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

TextStyle housePlaceCityStyle(ThemeData theme) {
  return theme.textTheme.bodyMedium!.copyWith(
    fontWeight: FontWeight.w800,
    height: 1.2,
    color: theme.colorScheme.onSurface,
  );
}

TextStyle housePlaceNeighborhoodStyle(ThemeData theme) {
  return theme.textTheme.bodySmall!.copyWith(
    color: theme.colorScheme.onSurfaceVariant,
    height: 1.2,
  );
}
