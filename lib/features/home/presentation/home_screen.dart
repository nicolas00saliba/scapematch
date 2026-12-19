import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/features/scape_points/domain/passport_callout.dart';
import 'package:scapematch/features/scape_points/presentation/passport_book_provider.dart';
import 'package:scapematch/features/scape_points/presentation/passport_callout_view.dart';
import 'package:scapematch/features/scape_points/presentation/rewards_program_view.dart';
import 'package:scapematch/core/ui/app_scaffold.dart';
import 'package:scapematch/core/ui/example_data_banner.dart';
import 'package:scapematch/core/ui/pull_to_refresh.dart';
import 'package:scapematch/features/home/presentation/store_launch_banner.dart';
import 'package:scapematch/core/ui/scape_logo.dart';
import 'package:scapematch/core/ui/window_class.dart';
import 'package:scapematch/features/catalog/presentation/houses_section.dart';
import 'package:scapematch/features/catalog/presentation/other_houses_section.dart';
import 'package:scapematch/features/catalog/presentation/room_catalog_view_model.dart';
import 'package:scapematch/features/catalog/presentation/rooms_carousel.dart';
import 'package:scapematch/features/cities/presentation/cities_provider.dart';
import 'package:scapematch/features/cities/presentation/city_selector.dart';
import 'package:scapematch/features/groups/presentation/find_groups_section.dart';
import 'package:scapematch/features/groups/presentation/find_groups_view_model.dart';
import 'package:scapematch/features/groups/presentation/game_type_selector.dart';
import 'package:scapematch/features/news/presentation/news_section.dart';
import 'package:scapematch/features/promos/presentation/promo_carousel.dart';

/// Home: cidade e jogo, grupos, promoções, novidades, casas e salas.
/// No site, promoções e novidades ficam lado a lado logo abaixo da busca,
/// e os grupos viram uma grade compacta.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final desktop = isScapeDesktop(context);
    final showPromos = ref.watch(visiblePromoFlyersProvider).isNotEmpty;
    final showLaunch = ref.watch(storeLaunchVisibleProvider);
    // O cartão das lojas fica separado do cabeçalho por
    // [StoreLaunchBanner.headerGap]. No celular os vãos de 6px do selo
    // de demonstração continuam fechados, para as promoções caberem
    // na primeira tela.
    // Até 1280 a Home continua na largura da janela: a primeira fileira
    // de grupos precisa caber sem rolar. Acima disso, a coluna para em
    // [AppScaffold.listingMax] e fica no centro.
    final window = MediaQuery.sizeOf(context).width;
    return AppScaffold(
      desktopMaxWidth: window > homeWebGridFourColumns
          ? AppScaffold.listingMax
          : null,
      body: PullToRefresh(
        onRefresh: () => _reload(ref),
        child: SingleChildScrollView(
          physics: pullToRefreshPhysics,
          padding: const EdgeInsets.only(bottom: 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showLaunch) StoreLaunchBanner(embedDemoChip: desktop),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  showLaunch ? StoreLaunchBanner.headerGap : 8,
                  16,
                  0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _HomeHeader(showWordmark: !desktop),
                    if (!showLaunch || !desktop) ...[
                      if (!(showLaunch && !desktop)) const SizedBox(height: 6),
                      const ExampleDataBanner(),
                      if (!(showLaunch && !desktop)) const SizedBox(height: 6),
                    ],
                    FindGroupsSection(
                      belowSearch: desktop ? const _DesktopHighlights() : null,
                    ),
                    if (!desktop && showPromos) ...const [
                      SizedBox(height: 12),
                      PromoCarousel(),
                    ],
                    const SizedBox(height: 12),
                    RewardsBanner(
                      onTap: () => context.push('/account/rewards'),
                    ),
                    const SizedBox(height: 12),
                    const _PassportSlot(),
                    if (!desktop) ...const [
                      SizedBox(height: 12),
                      NewsSection(),
                    ],
                    const SizedBox(height: 12),
                    const HousesSection(),
                    const SizedBox(height: 16),
                    const OtherHousesSection(),
                    const SizedBox(height: 12),
                    const RoomsCarousel(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Puxar para atualizar: relê grupos, novidades, casas, salas e cidades,
  /// com as fotos assinadas de novo.
  Future<void> _reload(WidgetRef ref) {
    return reloadProviders(ref, [
      findGroupsViewModelProvider.future,
      homeNewsProvider.future,
      homeHousesProvider.future,
      otherHousesProvider.future,
      roomCatalogViewModelProvider.future,
      citiesProvider.future,
    ]);
  }
}

/// Promoções e novidades no topo do site, na mesma faixa.
class _DesktopHighlights extends ConsumerWidget {
  const _DesktopHighlights();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final promos = ref.watch(visiblePromoFlyersProvider).isNotEmpty;
    final newsEmpty =
        ref.watch(homeNewsProvider).asData?.value.isEmpty ?? false;
    if (!promos) {
      return const NewsSection();
    }
    // Sem novidade na cidade, a coluna vazia não come metade da faixa.
    if (newsEmpty) {
      return const PromoCarousel();
    }
    return const Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: PromoCarousel()),
        SizedBox(width: 20),
        Expanded(child: NewsSection()),
      ],
    );
  }
}

class _PassportSlot extends ConsumerWidget {
  const _PassportSlot();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final book = ref.watch(passportBookProvider).asData?.value;
    if (book == null || passportProgressLine(book) == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PassportCalloutView(book: book),
    );
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({required this.showWordmark});

  final bool showWordmark;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (showWordmark) ...const [
          ScapeLogo(variant: ScapeLogoVariant.mark, height: 28),
          SizedBox(width: 8),
        ],
        // A cidade encolhe com reticências. O jogo fica da largura do rótulo.
        const Expanded(child: CitySelector(compact: true)),
        const SizedBox(width: 8),
        const GameTypeSelector(),
      ],
    );
  }
}
