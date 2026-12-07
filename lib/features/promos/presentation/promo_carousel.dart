import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/mode/app_mode.dart';
import 'package:scapematch/core/sharing/external_url_launch.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/arrow_carousel.dart';
import 'package:scapematch/features/promos/data/partner_promotions.dart';
import 'package:scapematch/providers/repositories.dart';

export 'package:scapematch/features/promos/data/partner_promotions.dart'
    show partnerPromotions;

/// Cartões da demonstração. O nome antigo permanece para os testes do carrossel.
const promoFlyers = partnerPromotions;

/// Aviso fixo: a oferta é da casa. O checkout do EscapeMatch não a aplica.
const promoCheckoutDisclaimer =
    'Oferta da casa. O pagamento no EscapeMatch não aplica este desconto.';

/// Ofertas reais só na demonstração. O modo real não as carrega daqui:
/// publicar no app real exige a fonte no banco, e o checkout continua sem
/// abater o valor.
final visiblePromoFlyersProvider = Provider<List<PartnerPromotion>>((ref) {
  if (kAllowSampleData && ref.watch(backendPlanProvider).loadsSampleDatabase) {
    return promoFlyers;
  }
  return const [];
});

/// Promoções sem página própria: casa, sala, condição, validade e fonte.
class PromoCarousel extends ConsumerWidget {
  const PromoCarousel({super.key});

  static const gap = 12.0;

  /// Um cartão por faixa na coluna do celular. O texto da oferta não cabe
  /// em dois quadros de 250 px.
  static const preferredItemWidth = 420.0;
  static const cardHeight = 340.0;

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
            return _PromoCard(promo: flyers[index]);
          },
        ),
      ],
    );
  }
}

class _PromoCard extends StatelessWidget {
  const _PromoCard({required this.promo});

  final PartnerPromotion promo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final source = Uri.parse(promo.sourceUrl);
    return Semantics(
      container: true,
      label: promo.title,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            return FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: constraints.maxWidth,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(52, 12, 52, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${promo.venueName} · ${promo.city}',
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Sala: ${promo.roomLabel}',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        promo.title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(promo.benefit, style: theme.textTheme.bodyMedium),
                      const SizedBox(height: 4),
                      Text(promo.condition, style: theme.textTheme.bodySmall),
                      const SizedBox(height: 4),
                      Text(
                        'Validade: ${promo.validity}',
                        style: theme.textTheme.bodySmall,
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 0),
                            minimumSize: const Size(0, 32),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () => launchExternalUrl(source),
                          child: Text('Fonte: ${source.host}'),
                        ),
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: scheme.errorContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            promoCheckoutDisclaimer,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onErrorContainer,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Conferido em ${promo.checkedAtLabel}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
