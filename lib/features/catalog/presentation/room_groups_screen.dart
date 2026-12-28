import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/app/app_shell.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/app_scaffold.dart';
import 'package:scapematch/core/ui/pull_to_refresh.dart';
import 'package:scapematch/core/ui/scape_grid.dart';
import 'package:scapematch/core/ui/scape_back_button.dart';
import 'package:scapematch/core/ui/example_data_banner.dart';
import 'package:scapematch/core/ui/status_views.dart';
import 'package:scapematch/features/analytics/venue_analytics.dart';
import 'package:scapematch/features/catalog/domain/room_listing.dart';
import 'package:scapematch/features/catalog/presentation/house_link.dart';
import 'package:scapematch/features/cities/presentation/selected_city_controller.dart';
import 'package:scapematch/features/community/presentation/persisted_blocks.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/presentation/group_search_filters.dart';
import 'package:scapematch/features/groups/presentation/group_card.dart';
import 'package:scapematch/features/social/domain/social_rules.dart';
import 'package:scapematch/features/social/presentation/social_providers.dart';
import 'package:scapematch/providers/repositories.dart';

/// Grupos da cidade que jogam nesta sala.
class RoomGroupsScreen extends ConsumerWidget {
  const RoomGroupsScreen({super.key, required this.roomId});

  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final listing = ref.watch(roomListingProvider(roomId));
    final groups = ref.watch(roomGroupsProvider(roomId));
    final title = listing.asData?.value?.room.name ?? 'Grupos da sala';

    return ScapeOutsideShellTabs(
      child: AppScaffold(
        desktopMaxWidth: AppScaffold.listingMax,
        appBar: AppBar(leading: const ScapeBackButton(), title: Text(title)),
        body: groups.when(
          skipError: true,
          skipLoadingOnReload: true,
          loading: () =>
              const LoadingView(message: 'Carregando grupos desta sala...'),
          error: (error, stackTrace) => ErrorView(
            message: 'Não foi possível carregar os grupos desta sala.',
            onRetry: () => ref.invalidate(roomGroupsProvider(roomId)),
          ),
          data: (items) {
            if (persistedBlocksPending(ref)) {
              return const LoadingView(
                message: 'Carregando grupos desta sala...',
              );
            }
            final room = listing.asData?.value;
            final friendIds =
                ref.watch(socialViewProvider).asData?.value?.friendIds ??
                const <String>{};
            final visible = [
              for (final group in items)
                if (!groupHiddenFromHome(ref, group)) group,
            ];
            return PullToRefresh(
              onRefresh: () => reloadProviders(ref, [
                roomGroupsProvider(roomId).future,
                roomListingProvider(roomId).future,
              ]),
              child: ListView(
                physics: pullToRefreshPhysics,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  const ExampleDataBanner(),
                  const SizedBox(height: 12),
                  if (room != null)
                    HouseLink(
                      houseId: room.houseId,
                      scope: 'grupos-${room.room.id}',
                      label: '${room.houseName} · ${room.cityName}',
                      maxLines: 2,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  const SizedBox(height: 12),
                  const GroupSearchFilterBar(),
                  const SizedBox(height: 12),
                  if (visible.isEmpty)
                    InlineNotice(
                      message: room == null
                          ? 'Essa sala não está no catálogo de exemplo.'
                          : 'Ainda não há grupo nesta sala. Crie um.',
                    )
                  else
                    ScapeWrapGrid(
                      maxColumns: 2,
                      children: [
                        for (final group in visible)
                          GroupCard(
                            group: group,
                            now: ref.watch(clockProvider).now(),
                            friendInside: SocialRules.groupHasFriend(
                              group,
                              friendIds,
                            ),
                            onTap: () => context.push('/groups/${group.id}'),
                          ),
                      ],
                    ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    key: AppKeys.roomGroupsCreate(roomId),
                    onPressed: room == null || !room.bookingsOpen
                        ? null
                        : () {
                            final houseId = listing.asData?.value?.houseId;
                            if (houseId != null) {
                              recordBookingClick(
                                venueId: houseId,
                                roomId: roomId,
                              );
                            }
                            context.push('/groups/new?roomId=$roomId');
                          },
                    icon: Icon(
                      room != null && !room.bookingsOpen
                          ? Icons.schedule
                          : Icons.add,
                    ),
                    label: Text(
                      room != null && !room.bookingsOpen
                          ? room.bookingsClosedLabel
                          : 'Criar grupo',
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

final roomListingProvider = FutureProvider.autoDispose
    .family<RoomListing?, String>((ref, roomId) {
      return ref.watch(catalogRepositoryProvider).findRoom(roomId);
    });

final roomGroupsProvider = FutureProvider.autoDispose
    .family<List<Group>, String>((ref, roomId) async {
      final cityId = ref.watch(selectedCityIdProvider);
      final groupsRepo = ref.watch(groupRepositoryProvider);
      final filters = ref.watch(groupSearchFiltersProvider);
      final groups = await groupsRepo.listByCity(cityId);
      return [
        for (final group in filterGroupsByEntrySearch(groups, filters))
          if (group.roomId == roomId) group,
      ];
    });
