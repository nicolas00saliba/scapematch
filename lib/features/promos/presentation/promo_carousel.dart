import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/arrow_carousel.dart';
import 'package:scapematch/features/promos/data/escape_match_promos.dart';
import 'package:scapematch/features/scape_points/presentation/reward_rules_controller.dart';

export 'package:scapematch/features/promos/data/escape_match_promos.dart'
    show EscapeMatchPromo, escapeMatchPromos;

/// Ofertas da EscapeMatch com a regra padrão. A Home usa o provider,
/// que troca os números quando a regra vigente muda.
final promoFlyers = escapeMatchPromos(PublicRewardRules.fallback);

/// Promoções da EscapeMatch na demo e no modo real. Os percentuais
/// vêm de [rewardRulesProvider], a mesma fonte do cadastro e dos pontos.
final visiblePromoFlyersProvider = Provider<List<EscapeMatchPromo>>((ref) {
  return escapeMatchPromos(ref.watch(rewardRulesProvider));
});

/// Carrossel da Home. O toque abre o cadastro ou a carteira de pontos.
class PromoCarousel extends ConsumerWidget {
  const PromoCarousel({super.key});

  static const gap = 12.0;

  /// Um cartão por faixa no celular. No site, dois cabem na coluna.
  static const preferredItemWidth = 300.0;
  static const cardHeight = 220.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final flyers = ref.watch(visiblePromoFlyersProvider);
    if (flyers.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      key: AppKeys.promoCarousel,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: theme.colorScheme.tertiary,
                shape: BoxShape.circle,
                border: Border.all(color: theme.colorScheme.onTertiary),
              ),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(
                  Icons.local_offer_outlined,
                  size: 16,
                  color: theme.colorScheme.onTertiary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'Promoções',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ArrowCarousel(
          id: 'promos',
          height: cardHeight,
          itemCount: flyers.length,
          gap: gap,
          preferredItemWidth: preferredItemWidth,
          showDots: true,
          loop: true,
          autoAdvance: true,
          itemBuilder: (context, index) {
            return _PromoCard(promo: flyers[index], tone: index);
          },
        ),
      ],
    );
  }
}

class _PromoCard extends StatelessWidget {
  const _PromoCard({required this.promo, required this.tone});

  final EscapeMatchPromo promo;
  final int tone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ink = _ink(scheme);
    return Semantics(
      container: true,
      button: true,
      label: promo.title,
      child: Material(
        color: ink.background,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push(promo.route),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: ink.accent, width: 8)),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(56, 16, 56, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    promo.kicker,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: ink.foreground,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    promo.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: ink.foreground,
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: Text(
                      promo.detail,
                      overflow: TextOverflow.fade,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: ink.foreground,
                        height: 1.25,
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          promo.action,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: ink.foreground,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 18,
                        color: ink.foreground,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  _PromoInk _ink(ColorScheme scheme) {
    switch (tone % 3) {
      case 1:
        return _PromoInk(
          background: scheme.tertiaryContainer,
          foreground: scheme.onTertiaryContainer,
          accent: scheme.tertiary,
        );
      case 2:
        return _PromoInk(
          background: scheme.secondaryContainer,
          foreground: scheme.onSecondaryContainer,
          accent: scheme.secondary,
        );
      default:
        return _PromoInk(
          background: scheme.primaryContainer,
          foreground: scheme.onPrimaryContainer,
          accent: scheme.primary,
        );
    }
  }
}

class _PromoInk {
  const _PromoInk({
    required this.background,
    required this.foreground,
    required this.accent,
  });

  final Color background;
  final Color foreground;
  final Color accent;
}
