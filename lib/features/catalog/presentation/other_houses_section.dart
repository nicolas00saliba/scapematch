import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/arrow_carousel.dart';
import 'package:scapematch/core/ui/scape_logo.dart';
import 'package:scapematch/features/catalog/domain/unclaimed_house.dart';
import 'package:scapematch/features/catalog/presentation/house_place_line.dart';
import 'package:scapematch/features/cities/presentation/selected_city_controller.dart';
import 'package:scapematch/features/groups/presentation/find_groups_view_model.dart';
import 'package:scapematch/providers/repositories.dart';

/// Casas do catálogo nacional que ainda não são parceiras.
final otherHousesProvider = FutureProvider.autoDispose<List<UnclaimedHouse>>((
  ref,
) async {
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
        final query = ref.watch(groupSearchQueryProvider).trim().toLowerCase();
        final visible = [
          for (final house in listings)
            if (query.isEmpty ||
                '${house.name} ${house.cityName} ${house.address}'
                    .toLowerCase()
                    .contains(query))
              house,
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
                final layout = CarouselLayout.fit(
                  viewport: constraints.maxWidth,
                  itemCount: visible.length,
                  preferredItemWidth: carouselPreferredItemWidth,
                );
                return ArrowCarousel(
                  id: 'other-houses',
                  height: 248,
                  itemCount: visible.length,
                  preferredItemWidth: carouselPreferredItemWidth,
                  itemBuilder: (context, index) {
                    return UnclaimedHouseCard(
                      house: visible[index],
                      width: layout.itemWidth,
                    );
                  },
                );
              },
            ),
          ],
        );
      },
    );
  }
}

class UnclaimedHouseCard extends StatelessWidget {
  const UnclaimedHouseCard({
    super.key,
    required this.house,
    required this.width,
  });

  final UnclaimedHouse house;
  final double width;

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
        width: width,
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
                      height: 96,
                      child: Center(
                        child: ScapeLogo(
                          variant: ScapeLogoVariant.mark,
                          height: 48,
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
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
