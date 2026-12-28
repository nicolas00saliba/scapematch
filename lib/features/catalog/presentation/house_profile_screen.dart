import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/core/imaging/room_banner.dart';
import 'package:scapematch/core/imaging/stock_photo.dart';
import 'package:scapematch/core/formatting/money_format.dart';
import 'package:scapematch/core/sharing/external_places.dart';
import 'package:scapematch/core/sharing/external_url.dart';
import 'package:scapematch/core/sharing/safe_external_url.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/app_scaffold.dart';
import 'package:scapematch/core/ui/pull_to_refresh.dart';
import 'package:scapematch/core/ui/scape_back_button.dart';
import 'package:scapematch/core/ui/scape_photo.dart';
import 'package:scapematch/core/ui/status_views.dart';
import 'package:scapematch/core/ui/window_class.dart';
import 'package:scapematch/features/catalog/data/catalog_repository.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/features/catalog/domain/house_listing.dart';
import 'package:scapematch/features/groups/presentation/group_search_filters.dart';
import 'package:scapematch/features/catalog/domain/player_range.dart';
import 'package:scapematch/features/analytics/venue_analytics.dart';
import 'package:scapematch/features/catalog/presentation/house_cover.dart';
import 'package:scapematch/features/community/presentation/persisted_blocks.dart';
import 'package:scapematch/features/catalog/presentation/house_link.dart';
import 'package:scapematch/features/catalog/presentation/house_place_line.dart';
import 'package:scapematch/features/catalog/presentation/room_labels.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/reviews/presentation/review_stars.dart';
import 'package:scapematch/features/groups/presentation/group_card.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';
import 'package:scapematch/providers/repositories.dart';

/// Casa, salas e as vagas que ainda não começaram.
class HouseProfile {
  const HouseProfile({required this.catalog, required this.groups});

  final HouseCatalog catalog;
  final List<Group> groups;

  EscapeHouse get house => catalog.house;
}

final houseProfileProvider = FutureProvider.autoDispose
    .family<HouseProfile?, String>((ref, houseId) async {
      final filters = ref.watch(groupSearchFiltersProvider);
      final catalog = ref.watch(catalogRepositoryProvider);
      final groupsRepo = ref.watch(groupRepositoryProvider);
      final now = ref.watch(clockProvider).now();
      final found = await catalog.findHouse(houseId);
      if (found == null) return null;
      final groups = filterGroupsByEntrySearch(
        await groupsRepo.listByCity(found.house.cityId),
        filters,
      );
      final upcoming = [
        for (final group in groups)
          if (group.houseId == houseId &&
              !group.isCancelled &&
              group.startsAt.isAfter(now))
            group,
      ]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
      return HouseProfile(catalog: found, groups: upcoming);
    });

/// Perfil da casa, no mesmo espírito de uma loja: capa, marca, endereço,
/// salas e as próximas vagas. A nota é a média das salas, pesada pela
/// quantidade de avaliações. Horário de funcionamento não entra aqui.
class HouseProfileScreen extends ConsumerWidget {
  const HouseProfileScreen({super.key, required this.houseId});

  final String houseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(houseProfileProvider(houseId));
    return profile.when(
      skipError: true,
      skipLoadingOnReload: true,
      loading: () => AppScaffold(
        appBar: AppBar(
          leading: const ScapeBackButton(),
          title: const Text('Casa'),
        ),
        body: const LoadingView(message: 'Carregando a casa...'),
      ),
      error: (error, stackTrace) => AppScaffold(
        appBar: AppBar(
          leading: const ScapeBackButton(),
          title: const Text('Casa'),
        ),
        body: ErrorView(
          message: 'Não foi possível carregar esta casa.',
          onRetry: () => ref.invalidate(houseProfileProvider(houseId)),
        ),
      ),
      data: (page) {
        if (page == null) {
          return AppScaffold(
            appBar: AppBar(
              leading: const ScapeBackButton(),
              title: const Text('Casa'),
            ),
            body: const Center(
              key: AppKeys.houseMissing,
              child: Text('Não encontramos essa casa.'),
            ),
          );
        }
        return RecordAnalyticsOnce(
          onRecord: () => recordVenueView(page.house.id),
          child: _HouseBody(page: page),
        );
      },
    );
  }
}

class _HouseBody extends StatelessWidget {
  const _HouseBody({required this.page});

  final HouseProfile page;

  @override
  Widget build(BuildContext context) {
    final wide = isScapeDesktop(context);
    final info = _HouseInfo(page: page);
    final lists = _HouseLists(page: page);
    return AppScaffold(
      desktopMaxWidth: AppScaffold.listingMax,
      key: AppKeys.houseProfile,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Cover(house: page.house, desktop: wide),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: wide ? 1100 : 720),
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: _pulled(page, [info])),
                          Expanded(child: _pulled(page, [lists])),
                        ],
                      )
                    : _pulled(page, [info, lists]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Lista da casa com puxar para atualizar: relê a casa, as salas e as vagas
/// e assina as fotos de novo.
Widget _pulled(HouseProfile page, List<Widget> children) {
  return Consumer(
    builder: (context, ref, _) => PullToRefresh(
      onRefresh: () =>
          reloadProviders(ref, [houseProfileProvider(page.house.id).future]),
      child: ListView(physics: pullToRefreshPhysics, children: children),
    ),
  );
}

class _Cover extends StatelessWidget {
  const _Cover({required this.house, required this.desktop});

  final EscapeHouse house;
  final bool desktop;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = houseCoverBannerHeight(
          width: constraints.maxWidth,
          desktop: desktop,
        );
        return SizedBox(
          key: AppKeys.houseCover,
          height: height,
          child: Stack(
            fit: StackFit.expand,
            children: [
              HouseCoverBanner(
                house: house,
                asset: houseCoverAssetOf(house),
                url: houseCoverUrlOf(house),
              ),
              const Positioned(
                left: 4,
                top: 4,
                child: ScapeCoverBackButton(size: 48),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _HouseInfo extends StatelessWidget {
  const _HouseInfo({required this.page});

  final HouseProfile page;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final house = page.house;
    final place = [
      if (page.catalog.cityName.isNotEmpty) page.catalog.cityName,
      if (house.neighborhood.isNotEmpty) house.neighborhood,
    ].join(' · ');
    final query = _mapQuery(house, page.catalog.cityName);
    final site = Uri.tryParse(house.website.trim());
    final siteOk = site != null && isSafeExternalWebUrl(site);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (house.logoAsset.isNotEmpty)
            HouseLogo(
              asset: house.logoAsset,
              onDark: house.logoOnDark,
              size: 56,
            ),
          if (house.logoAsset.isNotEmpty) const SizedBox(height: 12),
          if (!house.receivesPayments) ...[
            Text(
              reservasEmBreveLabel,
              key: AppKeys.houseBookingsClosed(house.id),
              style: theme.textTheme.titleMedium?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
          ],
          Text(
            house.name,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
          if (_houseRating(page.catalog.rooms) case final rating?) ...[
            const SizedBox(height: 8),
            ReviewOverallLine(average: rating.average, count: rating.count),
          ],
          if (place.isNotEmpty) ...[
            const SizedBox(height: 4),
            HousePlaceLine(
              city: page.catalog.cityName,
              neighborhood: house.neighborhood,
            ),
          ],
          if (house.streetAddress.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              house.streetAddress,
              key: AppKeys.roomAddress,
              style: theme.textTheme.bodyLarge,
            ),
          ],
          if (query != null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: AppKeys.openMaps,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: () => openExternalUrl(googleMapsUri(query)),
                  icon: const Icon(Icons.map_outlined),
                  label: const Text(GroupMessages.openMaps),
                ),
                OutlinedButton.icon(
                  key: AppKeys.openWaze,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: () => openExternalUrl(wazeUri(query)),
                  icon: const Icon(Icons.navigation_outlined),
                  label: const Text(GroupMessages.openWaze),
                ),
              ],
            ),
          ],
          if (siteOk) ...[
            const SizedBox(height: 4),
            TextButton.icon(
              key: AppKeys.houseWebsite,
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => openExternalUrl(site),
              icon: const Icon(Icons.language),
              label: const Text('Site oficial'),
            ),
          ],
        ],
      ),
    );
  }
}

class _HouseLists extends ConsumerWidget {
  const _HouseLists({required this.page});

  final HouseProfile page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final now = ref.watch(clockProvider).now();
    final visibleGroups = [
      for (final group in page.groups)
        if (!groupHiddenFromHome(ref, group)) group,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Salas',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          if (page.catalog.rooms.isEmpty)
            const Text('Esta casa ainda não publicou salas.')
          else
            for (final room in page.catalog.rooms) ...[
              _RoomTile(
                room: room,
                acceptsBookings: page.house.receivesPayments,
              ),
              const SizedBox(height: 8),
            ],
          const SizedBox(height: 16),
          Text(
            'Próximas vagas',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          const GroupSearchFilterBar(),
          const SizedBox(height: 12),
          if (persistedBlocksPending(ref))
            const Text('Carregando as vagas desta casa...')
          else if (visibleGroups.isEmpty)
            const Text('Não há vaga aberta nesta casa agora.')
          else
            for (final group in visibleGroups) ...[
              GroupCard(
                group: group,
                now: now,
                onTap: () => context.push('/groups/${group.id}'),
              ),
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }
}

RoomRating? _houseRating(List<EscapeRoom> rooms) {
  final rated = [
    for (final room in rooms)
      if (room.rating != null)
        (average: room.rating!.average, count: room.rating!.count),
  ];
  final average = venueWeightedAverage(rated);
  if (average == null) return null;
  final count = rated.fold<int>(0, (sum, room) => sum + room.count);
  return RoomRating(average: average, count: count);
}

class _RoomTile extends StatelessWidget {
  const _RoomTile({required this.room, required this.acceptsBookings});

  final EscapeRoom room;
  final bool acceptsBookings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sourceThumb = roomThumbAsset(room);
    final portraitThumb = roomPhotoIsSixtyMinutosPoster(sourceThumb);
    final thumb = portraitThumb ? sourceThumb : roomLandscapeAsset(sourceThumb);
    final thumbUrl = roomCoverUrl(room);
    final thumbAspect = portraitThumb ? roomFullPortraitAspect(thumb) : 96 / 72;
    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: AppKeys.houseRoom(room.id),
        onTap: () => context.push('/salas/${room.id}'),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: portraitThumb ? 72 : 96,
                    height: portraitThumb ? 72 / thumbAspect : 72,
                    child: ScapePhoto(
                      asset: thumb,
                      url: thumbUrl,
                      fit: BoxFit.cover,
                      semanticLabel: room.name,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        room.name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${room.durationMinutes} min · ${playerRangeLabel(minimum: room.minimumPlayers, maximum: room.capacity)}',
                      ),
                      if (room.rating != null) ...[
                        const SizedBox(height: 4),
                        RoomRatingChip(rating: room.rating!, size: 14),
                      ],
                      if (acceptsBookings && room.pricePublished)
                        Text(
                          '${formatPrice(room.priceCents)} por pessoa',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w800,
                          ),
                        )
                      else
                        Text(
                          reservasEmBreveLabel,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Foto da sala. Se a única imagem for a logo, ela entra como miniatura.
String roomThumbAsset(EscapeRoom room) {
  if (room.photoPaths.isNotEmpty) {
    final first = room.photoPaths.first;
    if (first.startsWith('https://')) return '';
    return realPhotoAsset(first);
  }
  for (final asset in room.photoAssets) {
    if (realPhotoAsset(asset).isEmpty) continue;
    if (_isRoomPhoto(asset, room)) return asset;
  }
  if (room.logoAsset.isNotEmpty && realPhotoAsset(room.logoAsset).isNotEmpty) {
    return room.logoAsset;
  }
  for (final asset in room.photoAssets) {
    final real = realPhotoAsset(asset);
    if (real.isNotEmpty) return real;
  }
  return '';
}

bool _isRoomPhoto(String asset, EscapeRoom room) {
  if (asset.isEmpty) return false;
  if (asset == room.logoAsset) return false;
  return !asset.contains('/logo.');
}

String? _mapQuery(EscapeHouse house, String cityName) {
  if (house.streetAddress.isNotEmpty) {
    return '${house.streetAddress}, ${house.neighborhood}, $cityName';
  }
  if (house.latitude == 0 && house.longitude == 0) return null;
  return '${house.latitude},${house.longitude}';
}
