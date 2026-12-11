import 'dart:async';
import 'dart:math' as math;

import 'package:dominio/dominio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/core/ui/app_keys.dart';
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

  /// Borda colorida e o respiro interno do texto. A altura usa a mesma conta.
  static const contentInset = 40.0;

  /// Setas só a partir daqui, fora do cartão. Abaixo disso a fresta basta.
  static const arrowBreakpoint = 600.0;

  /// Permite o avanço sozinho sob o binding de teste.
  @visibleForTesting
  static bool debugAllowAutoAdvanceInTests = false;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final flyers = ref.watch(visiblePromoFlyersProvider);
    if (flyers.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return LayoutBuilder(
      key: AppKeys.promoCarousel,
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= arrowBreakpoint;
        final side = wide ? 48.0 * 2 : 0.0;
        final inset = wide ? 0.0 : 20.0;
        const fraction = 0.88;
        final viewport = math.max(1.0, constraints.maxWidth - side - inset);
        final cardWidth = math.max(1.0, viewport * fraction - gap);
        final height = promoCardHeight(context, flyers, cardWidth);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PromoHeading(theme: theme),
            const SizedBox(height: 6),
            _PromoPeek(flyers: flyers, height: height, wide: wide),
          ],
        );
      },
    );
  }
}

/// Faixa com fresta do próximo cartão. Sem setas abaixo de 600 px.
class _PromoPeek extends StatefulWidget {
  const _PromoPeek({
    required this.flyers,
    required this.height,
    required this.wide,
  });

  final List<EscapeMatchPromo> flyers;
  final double height;
  final bool wide;

  @override
  State<_PromoPeek> createState() => _PromoPeekState();
}

class _PromoPeekState extends State<_PromoPeek> {
  late final PageController _page;
  Timer? _timer;
  var _index = 0;
  var _hover = false;
  var _pointers = 0;

  @override
  void initState() {
    super.initState();
    _page = PageController(viewportFraction: 0.88);
    _arm();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _page.dispose();
    super.dispose();
  }

  bool get _auto {
    if (widget.flyers.length <= 1) return false;
    final tests = WidgetsBinding.instance.runtimeType.toString().contains(
      'Test',
    );
    if (tests && !PromoCarousel.debugAllowAutoAdvanceInTests) return false;
    return true;
  }

  void _arm() {
    _timer?.cancel();
    _timer = null;
    if (!_auto || _hover || _pointers > 0 || !mounted) return;
    _timer = Timer(const Duration(seconds: 5), () {
      if (!mounted) return;
      _go(_index + 1);
      _arm();
    });
  }

  void _go(int raw) {
    final count = widget.flyers.length;
    if (count <= 1 || !_page.hasClients) return;
    final next = ((raw % count) + count) % count;
    _page.animateToPage(
      next,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final view = RepaintBoundary(
      key: AppKeys.carouselFrame('promos'),
      child: SizedBox(
        height: widget.height,
        child: MouseRegion(
          onEnter: (_) {
            _hover = true;
            _arm();
          },
          onExit: (_) {
            _hover = false;
            _arm();
          },
          child: Listener(
            onPointerDown: (_) {
              _pointers += 1;
              _arm();
            },
            onPointerUp: (_) {
              _pointers = math.max(0, _pointers - 1);
              _arm();
            },
            onPointerCancel: (_) {
              _pointers = math.max(0, _pointers - 1);
              _arm();
            },
            child: Padding(
              padding: EdgeInsets.only(left: widget.wide ? 0 : 20),
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(
                  dragDevices: const {
                    PointerDeviceKind.touch,
                    PointerDeviceKind.mouse,
                    PointerDeviceKind.stylus,
                    PointerDeviceKind.trackpad,
                  },
                ),
                child: PageView.builder(
                  controller: _page,
                  padEnds: false,
                  itemCount: widget.flyers.length,
                  onPageChanged: (index) {
                    setState(() => _index = index);
                    _arm();
                  },
                  itemBuilder: (context, index) {
                    return Padding(
                      key: AppKeys.carouselItem('promos', index),
                      padding: const EdgeInsets.only(right: PromoCarousel.gap),
                      child: _PromoCard(
                        promo: widget.flyers[index],
                        tone: index,
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (widget.wide)
              _PromoArrow(
                key: AppKeys.carouselPrevious('promos'),
                icon: Icons.chevron_left,
                tooltip: 'Anterior',
                onPressed: () => _go(_index - 1),
              ),
            Expanded(child: view),
            if (widget.wide)
              _PromoArrow(
                key: AppKeys.carouselNext('promos'),
                icon: Icons.chevron_right,
                tooltip: 'Próxima',
                onPressed: () => _go(_index + 1),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          key: AppKeys.promoDots,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var index = 0; index < widget.flyers.length; index++)
              Container(
                width: 6,
                height: 6,
                margin: EdgeInsets.only(left: index == 0 ? 0 : 8),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: index == _index
                      ? scheme.tertiary
                      : scheme.tertiary.withValues(alpha: 0.35),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _PromoArrow extends StatelessWidget {
  const _PromoArrow({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon),
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        fixedSize: const Size(48, 48),
      ),
    );
  }
}

class _PromoHeading extends StatelessWidget {
  const _PromoHeading({required this.theme});

  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Row(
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
    );
  }
}

/// Altura do cartão mais alto, na largura real do quadro. Sem altura fixa
/// sobrando embaixo e sem cortar o texto.
double promoCardHeight(
  BuildContext context,
  List<EscapeMatchPromo> promos,
  double itemWidth,
) {
  final theme = Theme.of(context);
  final scaler = MediaQuery.textScalerOf(context);
  final direction = Directionality.of(context);
  final inner = math.max(1.0, itemWidth - PromoCarousel.contentInset);
  var tallest = 0.0;
  for (final promo in promos) {
    final kicker = _lineHeight(
      promo.kicker,
      theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800),
      scaler,
      direction,
      inner,
      1,
    );
    final title = _lineHeight(
      promo.title,
      theme.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w800,
        height: 1.1,
      ),
      scaler,
      direction,
      inner,
      2,
    );
    final detail = _lineHeight(
      promo.detail,
      theme.textTheme.bodyMedium?.copyWith(fontSize: 14, height: 20 / 14),
      scaler,
      direction,
      inner,
      3,
    );
    final action = _lineHeight(
      promo.action,
      theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800),
      scaler,
      direction,
      inner,
      1,
    );
    final height =
        16 + kicker + 6 + title + 8 + detail + 8 + math.max(action, 18) + 14;
    if (height > tallest) tallest = height;
  }
  return tallest.ceilToDouble() + 16;
}

double _lineHeight(
  String text,
  TextStyle? style,
  TextScaler scaler,
  TextDirection direction,
  double width,
  int? maxLines,
) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textScaler: scaler,
    textDirection: direction,
    maxLines: maxLines,
  )..layout(maxWidth: width);
  return painter.height;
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
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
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
                  Text(
                    promo.detail,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: ink.foreground,
                      fontSize: 14,
                      height: 20 / 14,
                    ),
                  ),
                  const SizedBox(height: 8),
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
