import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/status_views.dart';
import 'package:scapematch/features/auth/presentation/auth_controller.dart';
import 'package:scapematch/features/catalog/domain/catalog_search.dart';
import 'package:scapematch/features/catalog/domain/house_listing.dart';
import 'package:scapematch/features/catalog/domain/room_listing.dart';
import 'package:scapematch/features/catalog/domain/unclaimed_house.dart';
import 'package:scapematch/features/catalog/presentation/house_link.dart';
import 'package:scapematch/features/catalog/presentation/houses_section.dart';
import 'package:scapematch/features/catalog/presentation/other_houses_section.dart';
import 'package:scapematch/features/catalog/presentation/room_catalog_view_model.dart';
import 'package:scapematch/features/catalog/presentation/rooms_carousel.dart';
import 'package:scapematch/features/community/domain/community_board.dart';
import 'package:scapematch/features/groups/domain/game_type.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/presentation/find_groups_view_model.dart';
import 'package:scapematch/features/social/domain/social_models.dart';
import 'package:scapematch/features/social/domain/social_rules.dart';
import 'package:scapematch/features/social/presentation/social_providers.dart';

/// Resultados da busca da Home: casas, salas e grupos da cidade.
///
/// Só entra com texto. A Home sem busca continua nas faixas de sempre.
class HomeSearchResults extends ConsumerWidget {
  const HomeSearchResults({
    super.key,
    required this.query,
    required this.cityName,
    required this.gameTypeId,
  });

  final String query;
  final String? cityName;
  final String gameTypeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(filteredGroupsProvider);
    final houses = ref.watch(homeHousesProvider);
    final rooms = ref.watch(roomCatalogViewModelProvider);
    final others = ref.watch(otherHousesProvider);

    final groupsReady = groups.hasValue || groups.hasError;
    final housesReady = houses.hasValue || houses.hasError;
    final roomsReady = rooms.hasValue || rooms.hasError;
    // A ficha nacional pode falhar sem derrubar a busca. Enquanto ela
    // carrega, ainda não dá para dizer que não há casa.
    final othersReady = others.hasValue || others.hasError;

    if (!housesReady || !roomsReady || !othersReady) {
      return const InlineNotice(
        message: 'Carregando casas, salas e grupos...',
        loading: true,
      );
    }

    final matchedHouses = [
      for (final listing in houses.asData?.value ?? const <HouseListing>[])
        if (houseMatchesQuery(listing, query)) listing,
    ];
    final matchedRooms = [
      for (final listing in filterRoomsByGameType(
        rooms.asData?.value ?? const <RoomListing>[],
        gameTypeId,
      ))
        if (roomMatchesQuery(listing, query)) listing,
    ];
    final matchedOthers = [
      for (final house in others.asData?.value ?? const <UnclaimedHouse>[])
        if (unclaimedMatchesQuery(house, query)) house,
    ];
    final visibleGroups = groups.hasValue
        ? _visibleGroups(ref, groups.requireValue)
        : const <Group>[];

    final catalogFailed = houses.hasError || rooms.hasError;
    final groupsFailed = groups.hasError;
    final nothing =
        matchedHouses.isEmpty &&
        matchedRooms.isEmpty &&
        matchedOthers.isEmpty &&
        visibleGroups.isEmpty;

    if (nothing && catalogFailed) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (houses.hasError)
            InlineNotice(
              message: 'Não foi possível carregar as casas.',
              actionKey: AppKeys.housesRetry,
              actionLabel: 'Tentar de novo',
              onAction: () => ref.invalidate(homeHousesProvider),
            ),
          if (rooms.hasError)
            InlineNotice(
              message: 'Não foi possível carregar as salas.',
              actionLabel: 'Tentar de novo',
              onAction: () => ref.invalidate(roomCatalogViewModelProvider),
            ),
        ],
      );
    }

    // Grupo ainda carregando ou com erro: a lista de baixo já avisa.
    // Sem isso a busca diria que não há resultado cedo demais.
    if (nothing && (!groupsReady || groupsFailed)) {
      return const SizedBox.shrink();
    }

    if (nothing) {
      return InlineNotice(message: _emptyMessage());
    }

    final theme = Theme.of(context);

    return Column(
      key: AppKeys.homeSearchResults,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (houses.hasError)
          InlineNotice(
            message: 'Não foi possível carregar as casas.',
            actionKey: AppKeys.housesRetry,
            actionLabel: 'Tentar de novo',
            onAction: () => ref.invalidate(homeHousesProvider),
          ),
        if (rooms.hasError)
          InlineNotice(
            message: 'Não foi possível carregar as salas.',
            actionLabel: 'Tentar de novo',
            onAction: () => ref.invalidate(roomCatalogViewModelProvider),
          ),
        if (matchedHouses.isNotEmpty || matchedOthers.isNotEmpty) ...[
          _sectionTitle(theme, 'Casas'),
          const SizedBox(height: 8),
          for (final listing in matchedHouses) ...[
            _HouseResult(listing: listing),
            const SizedBox(height: 8),
          ],
          for (final house in matchedOthers) ...[
            _UnclaimedResult(house: house),
            const SizedBox(height: 8),
          ],
        ],
        if (matchedRooms.isNotEmpty) ...[
          _sectionTitle(theme, 'Salas'),
          const SizedBox(height: 8),
          for (final listing in matchedRooms) ...[
            _RoomResult(listing: listing),
            const SizedBox(height: 8),
          ],
        ],
        if (visibleGroups.isNotEmpty) ...[
          _sectionTitle(theme, 'Grupos'),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  List<Group> _visibleGroups(WidgetRef ref, List<Group> items) {
    final viewer = ref.watch(authSessionProvider);
    ref.watch(communityTickProvider);
    final board = ref.watch(communityBoardProvider);
    final social = ref.watch(socialViewProvider).asData?.value;
    final crewId = ref.watch(crewSpotFilterProvider);
    final crewSeats = _crewSeats(social, crewId);
    return [
      for (final group in items)
        if (viewer == null || !board.hiddenFromHome(viewer.id, group))
          if (crewSeats == null ||
              SocialRules.groupFitsCrew(
                openSeats: group.openSeats,
                crewSeats: crewSeats,
              ))
            group,
    ];
  }

  int? _crewSeats(SocialView? social, String? crewId) {
    if (crewId == null || social == null) return null;
    for (final crew in social.readyCrews) {
      if (crew.id == crewId) return crew.acceptedCount;
    }
    return null;
  }

  String _emptyMessage() {
    final place = cityName ?? 'esta cidade';
    final text = query.trim();
    final kind = gameTypeId == GameTypes.all
        ? ''
        : ' de ${GameTypes.labelOf(gameTypeId)}';
    return 'Nada encontrado$kind com “$text” em $place.';
  }

  Widget _sectionTitle(ThemeData theme, String label) {
    return Text(
      label,
      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
    );
  }
}

class _HouseResult extends StatelessWidget {
  const _HouseResult({required this.listing});

  final HouseListing listing;

  @override
  Widget build(BuildContext context) {
    final place = housePlaceLabel(listing);
    final rooms = houseRoomCountLabel(listing.roomCount);
    final detail = place.isEmpty ? rooms : '$place · $rooms';
    return _ResultTile(
      tileKey: AppKeys.houseSearchResult(listing.house.id),
      icon: Icons.storefront_outlined,
      kind: 'Casa',
      title: listing.house.name,
      detail: detail,
      semanticsLabel: 'Casa ${listing.house.name}. $detail',
      onTap: () => openHouseProfile(context, listing.house.id),
    );
  }
}

class _UnclaimedResult extends StatelessWidget {
  const _UnclaimedResult({required this.house});

  final UnclaimedHouse house;

  @override
  Widget build(BuildContext context) {
    final detail = house.cityName.trim().isEmpty
        ? aindaNaoEstaLabel
        : '${house.cityName} · $aindaNaoEstaLabel';
    return _ResultTile(
      tileKey: AppKeys.unclaimedSearchResult(house.id),
      icon: Icons.storefront_outlined,
      kind: 'Casa',
      title: house.name,
      detail: detail,
      semanticsLabel: 'Casa ${house.name}. $detail',
      onTap: () => context.push('/catalogo/${house.id}'),
    );
  }
}

class _RoomResult extends StatelessWidget {
  const _RoomResult({required this.listing});

  final RoomListing listing;

  @override
  Widget build(BuildContext context) {
    return _ResultTile(
      tileKey: AppKeys.roomSearchResult(listing.room.id),
      icon: Icons.meeting_room_outlined,
      kind: 'Sala',
      title: listing.room.name,
      detail: listing.houseName,
      semanticsLabel: 'Sala ${listing.room.name}. ${listing.houseName}',
      onTap: () => context.push('/sala/${listing.room.id}'),
    );
  }
}

class _ResultTile extends StatelessWidget {
  const _ResultTile({
    required this.tileKey,
    required this.icon,
    required this.kind,
    required this.title,
    required this.detail,
    required this.semanticsLabel,
    required this.onTap,
  });

  final Key tileKey;
  final IconData icon;
  final String kind;
  final String title;
  final String detail;
  final String semanticsLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      button: true,
      label: semanticsLabel,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: tileKey,
          excludeFromSemantics: true,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
              child: Row(
                children: [
                  Icon(icon, color: scheme.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          kind,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (detail.trim().isNotEmpty)
                          Text(
                            detail,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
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
      ),
    );
  }
}
