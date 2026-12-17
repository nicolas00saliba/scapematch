import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/imaging/stock_photo.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/media_placeholder.dart';
import 'package:scapematch/core/ui/arrow_carousel.dart';
import 'package:scapematch/core/ui/capped_decode.dart';
import 'package:scapematch/core/ui/capped_network.dart';
import 'package:scapematch/core/ui/status_views.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/catalog/domain/house_listing.dart';
import 'package:scapematch/features/catalog/presentation/house_link.dart';
import 'package:scapematch/features/catalog/presentation/house_place_line.dart';
import 'package:scapematch/features/cities/presentation/selected_city_controller.dart';
import 'package:scapematch/features/groups/presentation/find_groups_view_model.dart';
import 'package:scapematch/providers/repositories.dart';

/// Casas visíveis da cidade, inclusive as que ainda não publicaram sala.
///
/// O tipo de jogo não entra: uma casa sem sala não tem tipo, e o mapa
/// "Perto de você" também lista a casa inteira.
final homeHousesProvider = FutureProvider.autoDispose<List<HouseListing>>((
  ref,
) async {
  final cityId = ref.watch(selectedCityIdProvider);
  return ref.watch(catalogRepositoryProvider).listHouseListings(cityId);
});

/// Faixa da marca. A logo fica contida; sem arquivo, entram as iniciais.
const houseCardImageHeight = 112.0;

/// Frase única do cartão, para o leitor de tela.
String houseCardLabel(HouseListing listing) {
  final place = housePlaceLabel(listing);
  final rooms = houseRoomCountLabel(listing.roomCount);
  final closed = listing.house.receivesPayments
      ? ''
      : ' $reservasEmBreveLabel.';
  if (place.isEmpty) return '${listing.house.name}. $rooms.$closed';
  return '${listing.house.name}. $place. $rooms.$closed';
}

/// Altura do cartão para o carrossel acompanhar o texto e o textScale.
double houseCardHeight(
  BuildContext context,
  HouseListing listing, {
  required double width,
}) {
  final theme = Theme.of(context);
  final scaler = MediaQuery.textScalerOf(context);
  final contentWidth = math.max(40.0, width - 24);
  final title = _lineHeight(
    listing.house.name,
    _titleStyle(theme),
    scaler,
    contentWidth,
    2,
  );
  final place = housePlaceLabel(listing);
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
  final count = _lineHeight(
    houseRoomCountLabel(listing.roomCount),
    _countStyle(theme),
    scaler,
    contentWidth,
    1,
  );
  final closed = listing.house.receivesPayments
      ? 0.0
      : 4 +
            _lineHeight(
              reservasEmBreveLabel,
              _countStyle(theme),
              scaler,
              contentWidth,
              1,
            );
  return (houseCardImageHeight +
          12 +
          title +
          placeHeight +
          4 +
          count +
          closed +
          12)
      .ceilToDouble();
}

double _lineHeight(
  String sample,
  TextStyle style,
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

TextStyle _titleStyle(ThemeData theme) {
  return theme.textTheme.titleSmall!.copyWith(
    fontWeight: FontWeight.w800,
    height: 1.2,
  );
}

TextStyle _countStyle(ThemeData theme) {
  return theme.textTheme.bodyMedium!.copyWith(
    fontWeight: FontWeight.w700,
    height: 1.2,
  );
}

/// Carrossel de casas da Home. Fica entre Novidades e Salas.
class HousesSection extends ConsumerWidget {
  const HousesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final houses = ref.watch(homeHousesProvider);

    return Column(
      key: AppKeys.housesSection,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Casas',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        houses.when(
          skipError: true,
          skipLoadingOnReload: true,
          loading: () =>
              const InlineNotice(message: 'Carregando casas...', loading: true),
          error: (error, stackTrace) => InlineNotice(
            message: 'Não foi possível carregar as casas.',
            actionKey: AppKeys.housesRetry,
            actionLabel: 'Tentar de novo',
            onAction: () => ref.invalidate(homeHousesProvider),
          ),
          data: (listings) {
            final query = ref.watch(groupSearchQueryProvider);
            final visible = [
              for (final listing in listings)
                if (_matchesHouseQuery(listing, query)) listing,
            ];
            if (visible.isEmpty) {
              final ofExample =
                  ref.watch(backendPlanProvider).loadsSampleDatabase
                  ? ' de exemplo'
                  : '';
              final message = query.trim().isEmpty
                  ? 'Ainda não há casas$ofExample nesta cidade.'
                  : 'Nenhuma casa com "$query" nesta cidade.';
              return InlineNotice(message: message);
            }
            return LayoutBuilder(
              builder: (context, constraints) {
                final layout = CarouselLayout.fit(
                  viewport: constraints.maxWidth,
                  itemCount: visible.length,
                  preferredItemWidth: carouselPreferredItemWidth,
                );
                final height = visible
                    .map(
                      (listing) => houseCardHeight(
                        context,
                        listing,
                        width: layout.itemWidth,
                      ),
                    )
                    .reduce(math.max)
                    .ceilToDouble();
                return ArrowCarousel(
                  id: 'houses',
                  height: height,
                  itemCount: visible.length,
                  preferredItemWidth: carouselPreferredItemWidth,
                  itemBuilder: (context, index) {
                    return HouseCard(listing: visible[index]);
                  },
                );
              },
            );
          },
        ),
      ],
    );
  }
}

bool _matchesHouseQuery(HouseListing listing, String query) {
  final text = query.trim().toLowerCase();
  if (text.isEmpty) return true;
  final haystack =
      '${listing.house.name} ${listing.house.neighborhood} ${listing.cityName}'
          .toLowerCase();
  return haystack.contains(text);
}

/// Cartão da casa: marca, nome, bairro ou cidade, e quantas salas tem.
class HouseCard extends StatelessWidget {
  const HouseCard({super.key, required this.listing});

  final HouseListing listing;

  @override
  Widget build(BuildContext context) {
    final house = listing.house;
    final place = housePlaceLabel(listing);
    return Semantics(
      key: AppKeys.houseCard(house.id),
      button: true,
      label: houseCardLabel(listing),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          excludeFromSemantics: true,
          onTap: () => openHouseProfile(context, house.id),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ExcludeSemantics(child: _HouseMark(listing: listing)),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      house.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: _titleStyle(Theme.of(context)),
                    ),
                    if (place.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      HousePlaceLine(
                        city: listing.cityName,
                        neighborhood: house.neighborhood,
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      houseRoomCountLabel(listing.roomCount),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _countStyle(Theme.of(context)),
                    ),
                    if (!house.receivesPayments) ...[
                      const SizedBox(height: 4),
                      Text(
                        reservasEmBreveLabel,
                        key: AppKeys.houseBookingsClosed(house.id),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _countStyle(Theme.of(context)).copyWith(
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Faixa da marca do cartão, nesta ordem:
/// 1. a logo da casa, quando o app tem uma;
/// 2. a capa da casa feita com a foto que ela subiu (a primeira sala, na
///    ordem de destaque, com foto), em URL assinada, ou a foto de sala do app;
/// 3. as iniciais, só quando não existe nenhuma foto.
class _HouseMark extends StatelessWidget {
  const _HouseMark({required this.listing});

  final HouseListing listing;

  @override
  Widget build(BuildContext context) {
    final house = listing.house;
    final asset = house.logoAsset;
    return SizedBox(
      height: houseCardImageHeight,
      width: double.infinity,
      child: asset.isEmpty
          ? _HousePhoto(listing: listing)
          : _houseLogo(context, house, asset),
    );
  }
}

/// Logo da casa, contida na faixa. Sem o arquivo, entram as iniciais.
Widget _houseLogo(BuildContext context, EscapeHouse house, String asset) {
  final theme = Theme.of(context);
  return ColoredBox(
    color: house.logoOnDark
        ? const Color(0xFF0E1716)
        : theme.colorScheme.surface,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Image(
        image: CappedAssetImage(asset),
        fit: BoxFit.contain,
        semanticLabel: 'Logo da ${house.name}',
        errorBuilder: (context, error, stackTrace) =>
            _HouseFallback(name: house.name),
      ),
    ),
  );
}

/// Foto de capa da casa. Sem foto, ou se a foto não carregar, as iniciais.
class _HousePhoto extends StatelessWidget {
  const _HousePhoto({required this.listing});

  final HouseListing listing;

  @override
  Widget build(BuildContext context) {
    final house = listing.house;
    final url = listing.coverUrl.startsWith('https://') ? listing.coverUrl : '';
    final asset = listing.coverAsset;
    final missing = const MediaPlaceholder(kind: MediaPlaceholderKind.house);
    if (url.isEmpty && realPhotoAsset(asset).isEmpty) {
      return const MediaPlaceholder(kind: MediaPlaceholderKind.house);
    }
    Widget assetOrInitials() {
      if (realPhotoAsset(asset).isEmpty) return missing;
      return Image(
        image: CappedAssetImage(realPhotoAsset(asset)),
        fit: BoxFit.cover,
        semanticLabel: 'Foto da ${house.name}',
        errorBuilder: (context, error, stackTrace) => missing,
      );
    }

    if (url.isEmpty) return assetOrInitials();
    return Image(
      image: cappedNetworkImage(url),
      fit: BoxFit.cover,
      gaplessPlayback: true,
      semanticLabel: 'Foto da ${house.name}',
      // Enquanto baixa, as iniciais. Se falhar, a foto do app ou as iniciais.
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (wasSynchronouslyLoaded || frame != null) return child;
        return missing;
      },
      errorBuilder: (context, error, stackTrace) => missing,
    );
  }
}

class _HouseFallback extends StatelessWidget {
  const _HouseFallback({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final initials = houseInitials(name);
    return ColoredBox(
      color: theme.colorScheme.primaryContainer,
      child: Center(
        child: initials.isEmpty
            ? Icon(
                Icons.storefront_outlined,
                size: 36,
                color: theme.colorScheme.primary,
              )
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  initials,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
      ),
    );
  }
}
