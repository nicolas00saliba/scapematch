import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/core/formatting/money_format.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/app_scaffold.dart';
import 'package:scapematch/core/ui/pull_to_refresh.dart';
import 'package:scapematch/core/ui/scape_back_button.dart';
import 'package:scapematch/core/ui/scape_photo.dart';
import 'package:scapematch/core/ui/status_views.dart';
import 'package:scapematch/core/ui/window_class.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/features/catalog/domain/player_range.dart';
import 'package:scapematch/features/catalog/domain/room_frame.dart';
import 'package:scapematch/features/catalog/domain/room_listing.dart';
import 'package:scapematch/features/catalog/presentation/house_link.dart';
import 'package:scapematch/features/catalog/presentation/room_catalog_view_model.dart';
import 'package:scapematch/features/catalog/presentation/room_labels.dart';
import 'package:scapematch/features/ranking/presentation/room_time_view.dart';

/// Sala aberta a partir do cartão. A capa continua o voo do Hero.
class RoomDetailScreen extends ConsumerWidget {
  const RoomDetailScreen({super.key, required this.roomId});

  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rooms = ref.watch(roomCatalogViewModelProvider);
    return rooms.when(
      skipError: true,
      loading: () => AppScaffold(
        appBar: AppBar(
          leading: const ScapeBackButton(),
          title: const Text('Sala'),
        ),
        body: const LoadingView(message: 'Carregando sala...'),
      ),
      error: (error, stackTrace) => AppScaffold(
        appBar: AppBar(leading: ScapeBackButton(), title: Text('Sala')),
        body: ErrorView(
          message: 'Não foi possível carregar esta sala.',
          onRetry: () => ref.invalidate(roomCatalogViewModelProvider),
        ),
      ),
      data: (listings) {
        RoomListing? listing;
        for (final item in listings) {
          if (item.room.id == roomId) {
            listing = item;
            break;
          }
        }
        if (listing == null) {
          return AppScaffold(
            appBar: AppBar(
              leading: const ScapeBackButton(),
              title: const Text('Sala'),
            ),
            body: const EmptyView(
              title: 'Sala não encontrada',
              message: 'Essa sala não está no catálogo desta cidade.',
              icon: Icons.meeting_room_outlined,
            ),
          );
        }
        return _RoomDetail(listing: listing);
      },
    );
  }
}

class _RoomDetail extends StatefulWidget {
  const _RoomDetail({required this.listing});

  final RoomListing listing;

  @override
  State<_RoomDetail> createState() => _RoomDetailState();
}

class _RoomDetailState extends State<_RoomDetail> {
  var _selected = 0;

  RoomListing get listing => widget.listing;

  @override
  void didUpdateWidget(covariant _RoomDetail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.listing.room.id != widget.listing.room.id) {
      _selected = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final desktop = isScapeDesktop(context);
    final story = _story(context, wideGallery: desktop, actions: !desktop);
    if (!desktop) {
      return AppScaffold(body: story);
    }
    return AppScaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: story),
          SizedBox(
            width: 340,
            child: Align(
              alignment: Alignment.topCenter,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(8, 24, 4, 28),
                child: _actionCard(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _story(
    BuildContext context, {
    required bool wideGallery,
    required bool actions,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final room = listing.room;
    final heroFrame = wideGallery ? RoomFrame.heroWide : RoomFrame.hero;
    final thumbFrame = wideGallery ? RoomFrame.galleryWide : RoomFrame.gallery;
    final shots = _shots(room, thumbFrame, heroFrame);
    final last = shots.length - 1;
    final shown = !wideGallery
        ? 0
        : _selected < 0
        ? 0
        : _selected > last
        ? last
        : _selected;
    final hero = shots[shown];
    return Consumer(
      builder: (context, ref, _) => PullToRefresh(
        onRefresh: () =>
            reloadProviders(ref, [roomCatalogViewModelProvider.future]),
        child: ListView(
          physics: pullToRefreshPhysics,
          key: AppKeys.roomDetail(room.id),
          padding: EdgeInsets.zero,
          children: [
            SizedBox(
              key: AppKeys.roomHero,
              height: heroFrame.height.toDouble(),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Hero(
                    tag: roomHeroTag(room.id),
                    child: Material(
                      type: MaterialType.transparency,
                      child: _shotPhoto(
                        hero,
                        heroFrame: true,
                        label: wideGallery ? null : room.name,
                      ),
                    ),
                  ),
                  const Positioned(
                    left: 0,
                    top: 0,
                    child: ScapeCoverBackButton(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    room.name,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 12),
                  HouseLink(
                    houseId: listing.houseId,
                    scope: 'detalhe-${room.id}',
                    label: '${listing.houseName} · ${listing.cityName}',
                    maxLines: 2,
                    leading: room.logoAsset.isEmpty
                        ? null
                        : HouseLogo(
                            asset: room.logoAsset,
                            onDark: room.logoOnDark,
                          ),
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _RoomFacts(room: room),
                  const SizedBox(height: 16),
                  Text(
                    'Sobre a sala',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      height: 22 / 14,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    room.theme,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 14,
                      height: 22 / 14,
                    ),
                  ),
                  RoomTimeSlot(roomId: room.id),
                  const SizedBox(height: 18),
                  Text(
                    'Fotos',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  LayoutBuilder(
                    key: AppKeys.roomGallery,
                    builder: (context, constraints) {
                      final itemWidth = math.max(
                        120.0,
                        constraints.maxWidth * 0.7,
                      );
                      return SizedBox(
                        height: 160,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: shots.length,
                          separatorBuilder: (context, index) =>
                              const SizedBox(width: 8),
                          itemBuilder: (context, index) {
                            final photo = ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: SizedBox(
                                width: itemWidth,
                                height: 160,
                                child: _shotPhoto(
                                  shots[index],
                                  heroFrame: false,
                                ),
                              ),
                            );
                            if (!wideGallery) return photo;
                            return _desktopThumb(
                              context,
                              shot: shots[index],
                              index: index,
                              selected: index == shown,
                              width: itemWidth,
                              height: 160,
                            );
                          },
                        ),
                      );
                    },
                  ),
                  if (actions) ...[
                    const SizedBox(height: 20),
                    _actions(context),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<_GalleryShot> _shots(
    EscapeRoom room,
    RoomFrame thumbFrame,
    RoomFrame heroFrame,
  ) {
    final pictures = room.pictures;
    if (pictures.isEmpty && room.photoUrls.isNotEmpty) {
      // Fotos que a casa subiu. Se uma não carregar, entra a foto do tema.
      return [
        for (var index = 0; index < room.photoUrls.length; index++)
          _GalleryShot(
            url: room.photoUrls[index],
            asset: roomCategoryImage(room.category),
            label: '${room.name}, foto ${index + 1}',
          ),
      ];
    }
    if (pictures.isEmpty) {
      final assets = roomPhotoGallery(room);
      return [
        for (var index = 0; index < assets.length; index++)
          _GalleryShot(
            asset: assets[index],
            label: '${room.name}, foto ${index + 1}',
          ),
      ];
    }
    return [
      for (var index = 0; index < pictures.length; index++)
        _GalleryShot(
          heroBytes: pictures[index].bytesFor(heroFrame),
          thumbBytes: pictures[index].bytesFor(thumbFrame),
          asset: roomCategoryImage(room.category),
          label: '${room.name}, foto ${index + 1}',
        ),
    ];
  }

  Widget _shotPhoto(
    _GalleryShot shot, {
    required bool heroFrame,
    String? label,
  }) {
    final bytes = heroFrame ? shot.heroBytes : shot.thumbBytes;
    final useBytes = bytes != null && bytes.isNotEmpty;
    return ScapePhoto(
      bytes: useBytes ? bytes : null,
      url: useBytes ? '' : shot.url,
      asset: useBytes ? '' : shot.asset,
      semanticLabel: label ?? shot.label,
    );
  }

  /// No site, a miniatura troca a capa. O celular continua só a faixa.
  Widget _desktopThumb(
    BuildContext context, {
    required _GalleryShot shot,
    required int index,
    required bool selected,
    required double width,
    required double height,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(12);
    return Semantics(
      button: true,
      selected: selected,
      label: shot.label,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: AppKeys.roomGalleryPhoto(index),
          onTap: () => setState(() => _selected = index),
          mouseCursor: SystemMouseCursors.click,
          borderRadius: radius,
          child: ExcludeSemantics(
            child: SizedBox(
              width: width,
              height: height,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: radius,
                    child: _shotPhoto(shot, heroFrame: false),
                  ),
                  if (selected)
                    Positioned.fill(
                      child: IgnorePointer(
                        key: AppKeys.roomGallerySelected,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: const BorderRadius.all(
                              Radius.circular(12),
                            ),
                            border: Border.all(color: scheme.primary, width: 3),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _actionCard(BuildContext context) {
    final theme = Theme.of(context);
    final room = listing.room;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HouseLink(
              houseId: listing.houseId,
              scope: 'acao-${listing.room.id}',
              label: listing.houseName,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${formatPrice(room.priceCents)} por pessoa',
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 16),
            _actions(context),
          ],
        ),
      ),
    );
  }

  Widget _actions(BuildContext context) {
    final room = listing.room;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton(
          key: AppKeys.roomFindGroup(room.id),
          style: FilledButton.styleFrom(minimumSize: const Size(48, 52)),
          onPressed: () => context.push('/rooms/${room.id}/groups'),
          child: const Text('Achar grupo'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          key: AppKeys.roomCreateGroup(room.id),
          style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () => context.push('/groups/new?roomId=${room.id}'),
          child: const Text('Criar grupo'),
        ),
      ],
    );
  }
}

class _RoomFacts extends StatelessWidget {
  const _RoomFacts({required this.room});

  final EscapeRoom room;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final players = playerRangeLabel(
      minimum: room.minimumPlayers,
      maximum: room.capacity,
    );
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _FactChip(
          icon: Icons.schedule,
          label: '${room.durationMinutes} min',
          scheme: scheme,
        ),
        _FactChip(icon: Icons.people_outline, label: players, scheme: scheme),
        _FactChip(
          icon: Icons.payments_outlined,
          label: formatPricePerPerson(room.priceCents, tight: true),
          scheme: scheme,
          price: true,
        ),
      ],
    );
  }
}

class _FactChip extends StatelessWidget {
  const _FactChip({
    required this.icon,
    required this.label,
    required this.scheme,
    this.price = false,
  });

  final IconData icon;
  final String label;
  final ColorScheme scheme;
  final bool price;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: price ? null : 36,
      constraints: const BoxConstraints(minHeight: 36),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: scheme.primary),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: price ? 20 : 14,
              height: price ? 28 / 20 : 20 / 14,
              fontWeight: price ? FontWeight.w700 : FontWeight.w500,
              color: const Color(0xFF1F2A27),
            ),
          ),
        ],
      ),
    );
  }
}

/// Uma foto da sala. Sem bytes, [asset] é a figura do tema.
class _GalleryShot {
  const _GalleryShot({
    required this.label,
    this.asset = '',
    this.url = '',
    this.heroBytes,
    this.thumbBytes,
  });

  final String label;
  final String asset;
  final String url;
  final Uint8List? heroBytes;
  final Uint8List? thumbBytes;
}
