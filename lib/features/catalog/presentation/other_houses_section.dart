import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/arrow_carousel.dart';
import 'package:scapematch/core/ui/compact_cards.dart';
import 'package:scapematch/core/ui/scape_logo.dart';
import 'package:scapematch/features/catalog/domain/catalog_search.dart';
import 'package:scapematch/features/catalog/domain/unclaimed_house.dart';
import 'package:scapematch/features/catalog/presentation/house_place_line.dart';
import 'package:scapematch/features/cities/presentation/selected_city_controller.dart';
import 'package:scapematch/features/groups/presentation/find_groups_view_model.dart';
import 'package:scapematch/providers/repositories.dart';

/// Casas do catálogo nacional que ainda não são parceiras.
final otherHousesProvider = FutureProvider<List<UnclaimedHouse>>((ref) async {
  final cityId = ref.watch(selectedCityIdProvider);
  return ref.watch(catalogRepositoryProvider).listUnclaimedByCity(cityId);
});

/// Bloco depois das parceiras. Some quando a cidade não tem ficha.
class OtherHousesSection extends ConsumerWidget {
  const OtherHousesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final houses = ref.watch(otherHousesProvider);
    return houses.when(
      skipLoadingOnReload: true,
      loading: () => const SizedBox.shrink(),
      error: (error, stackTrace) => const SizedBox.shrink(),
      data: (listings) {
        final query = ref.watch(groupSearchQueryProvider);
        final visible = [
          for (final house in listings)
            if (unclaimedMatchesQuery(house, query)) house,
        ];
        if (visible.isEmpty) return const SizedBox.shrink();
        final theme = Theme.of(context);
        return Column(
          key: AppKeys.otherHousesSection,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              outrasCasasTitulo,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, constraints) {
                // Um cartão só não estica até a faixa inteira no site.
                final stripWidth = visible.length == 1
                    ? math.min(compactCardWidth, constraints.maxWidth)
                    : constraints.maxWidth;
                final layout = CarouselLayout.fit(
                  viewport: stripWidth,
                  itemCount: visible.length,
                  preferredItemWidth: carouselPreferredItemWidth,
                );
                final height = visible
                    .map(
                      (house) => unclaimedHouseCardHeight(
                        context,
                        house,
                        width: layout.itemWidth,
                      ),
                    )
                    .reduce(math.max)
                    .ceilToDouble();
                return Align(
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    width: stripWidth,
                    child: ArrowCarousel(
                      id: 'other-houses',
                      height: height,
                      itemCount: visible.length,
                      preferredItemWidth: carouselPreferredItemWidth,
                      itemBuilder: (context, index) {
                        return UnclaimedHouseCard(house: visible[index]);
                      },
                    ),
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }
}

/// Altura do cartão para o carrossel acompanhar o texto e o textScale.
double unclaimedHouseCardHeight(
  BuildContext context,
  UnclaimedHouse house, {
  required double width,
}) {
  final theme = Theme.of(context);
  final scaler = MediaQuery.textScalerOf(context);
  final contentWidth = math.max(40.0, width - 24);
  final title = _lineHeight(
    house.name,
    theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
    scaler,
    contentWidth,
    2,
  );
  final place = house.cityName.trim();
  final placeHeight = place.isEmpty
      ? 0.0
      : 4 +
            math.max(
              housePlaceLogoSize,
              _lineHeight(
                place,
                housePlaceCityStyle(theme),
                scaler,
                contentWidth - housePlaceLogoSize - 4,
                1,
              ),
            );
  final notice =
      4 +
      _lineHeight(
        aindaNaoEstaLabel,
        theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700),
        scaler,
        contentWidth,
        2,
      );
  // Dois pixels cobrem o arredondamento da linha e a borda do cartão.
  return (64 + 10 + title + placeHeight + notice + 12 + 2).ceilToDouble();
}

double _lineHeight(
  String sample,
  TextStyle? style,
  TextScaler scaler,
  double maxWidth,
  int maxLines,
) {
  final painter = TextPainter(
    text: TextSpan(text: sample, style: style),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
    maxLines: maxLines,
    ellipsis: '…',
  )..layout(maxWidth: maxWidth);
  return painter.height;
}

class UnclaimedHouseCard extends StatelessWidget {
  const UnclaimedHouseCard({super.key, required this.house});

  final UnclaimedHouse house;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      key: AppKeys.unclaimedCard(house.id),
      button: true,
      label:
          '${house.name}. ${house.cityName}. $aindaNaoEstaLabel. ${pessoasQueremJogar(house.interestCount)}.',
      child: SizedBox(
        width: double.infinity,
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            excludeFromSemantics: true,
            onTap: () => context.push('/catalogo/${house.id}'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ExcludeSemantics(
                  child: ColoredBox(
                    color: scheme.surfaceContainerHighest,
                    child: const SizedBox(
                      height: 64,
                      child: Center(
                        child: ScapeLogo(
                          variant: ScapeLogoVariant.mark,
                          height: 32,
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        house.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      HousePlaceLine(city: house.cityName, neighborhood: ''),
                      const SizedBox(height: 4),
                      Text(
                        aindaNaoEstaLabel,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
