import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/app/app_shell.dart';
import 'package:scapematch/features/payments/presentation/seat_price_view.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/app_scaffold.dart';
import 'package:scapematch/core/ui/pull_to_refresh.dart';
import 'package:scapematch/core/ui/scape_back_button.dart';
import 'package:scapematch/core/imaging/stock_photo.dart';
import 'package:scapematch/core/ui/scape_photo.dart';
import 'package:scapematch/core/ui/status_views.dart';
import 'package:scapematch/core/ui/window_class.dart';
import 'package:scapematch/features/analytics/venue_analytics.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/features/catalog/domain/room_frame.dart';
import 'package:scapematch/features/catalog/domain/room_listing.dart';
import 'package:scapematch/features/catalog/presentation/house_link.dart';
import 'package:scapematch/features/catalog/presentation/room_catalog_view_model.dart';
import 'package:scapematch/features/catalog/presentation/room_labels.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';
import 'package:scapematch/features/ranking/presentation/room_time_view.dart';
import 'package:scapematch/features/reviews/presentation/room_reviews_section.dart';

/// Sala aberta a partir do cartão. A capa continua o voo do Hero.
class RoomDetailScreen extends ConsumerWidget {
  const RoomDetailScreen({super.key, required this.roomId});

  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rooms = ref.watch(roomCatalogViewModelProvider);
    return ScapeOutsideShellTabs(
      child: rooms.when(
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
      ),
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
  void initState() {
    super.initState();
    recordRoomView(venueId: listing.houseId, roomId: listing.room.id);
  }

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
      desktopMaxWidth: AppScaffold.listingMax,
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
    final shots = _shots(room, thumbFrame, heroFrame, wide: wideGallery);
    final last = shots.length - 1;
    final shown = !wideGallery
        ? 0
        : _selected < 0
        ? 0
        : _selected > last
        ? last
        : _selected;
    final hero = shots[shown];
    final portrait = roomPhotoIsFullPortrait(hero.asset);
    final portraitAspect = roomFullPortraitAspect(hero.asset);
    return Consumer(
      builder: (context, ref, _) => PullToRefresh(
        onRefresh: () =>
            reloadProviders(ref, [roomCatalogViewModelProvider.future]),
        child: ListView(
          physics: pullToRefreshPhysics,
          key: AppKeys.roomDetail(room.id),
          padding: EdgeInsets.zero,
          children: [
            _HeroFrame(
              wide: wideGallery,
              height: heroFrame.height.toDouble(),
              portrait: portrait,
              portraitAspect: portraitAspect,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Hero(
                    tag: roomHeroTag(room.id),
                    flightShuttleBuilder: portrait
                        ? (context, animation, direction, from, to) {
                            return _shotPhoto(
                              hero,
                              heroFrame: true,
                              fit: BoxFit.cover,
                            );
                          }
                        : null,
                    child: Material(
                      type: MaterialType.transparency,
                      child: _shotPhoto(
                        hero,
                        heroFrame: true,
                        fit: portrait ? BoxFit.contain : BoxFit.cover,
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
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 6),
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
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    GroupMessages.roomBounds(
                      minimum: room.minimumPlayers,
                      maximum: room.capacity,
                    ),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    GroupMessages.cancelWindowLabel(
                      GroupMessages.cancelHours(room.cancelWindow),
                    ),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${room.durationMinutes} min',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    room.theme,
                    style: theme.textTheme.bodyLarge?.copyWith(height: 1.4),
                  ),
                  const SizedBox(height: 12),
                  RoomReviewsSection(room: room),
                  RoomTimeSlot(roomId: room.id),
                  const SizedBox(height: 18),
                  Text(
                    'Fotos',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (wideGallery)
                    Wrap(
                      key: AppKeys.roomGallery,
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (var index = 0; index < shots.length; index++)
                          _desktopThumb(
                            context,
                            shot: shots[index],
                            index: index,
                            selected: index == shown,
                            width: _thumbWidth(shots[index], thumbFrame),
                            height: thumbFrame.height.toDouble(),
                          ),
                      ],
                    )
                  else
                    SizedBox(
                      key: AppKeys.roomGallery,
                      height: thumbFrame.height.toDouble(),
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: shots.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(width: 10),
                        itemBuilder: (context, index) {
                          final shot = shots[index];
                          final portraitThumb = roomPhotoIsFullPortrait(
                            shot.asset,
                          );
                          return ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: SizedBox(
                              width: _thumbWidth(shot, thumbFrame),
                              child: Material(
                                type: MaterialType.transparency,
                                child: InkWell(
                                  key: AppKeys.roomGalleryPhoto(index),
                                  onTap: () => _openPhoto(context, shot),
                                  child: _shotPhoto(
                                    shot,
                                    heroFrame: false,
                                    fit: portraitThumb
                                        ? BoxFit.contain
                                        : BoxFit.cover,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  if (actions) ...[
                    const SizedBox(height: 20),
                    _priceAndActions(context),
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
    RoomFrame heroFrame, {
    required bool wide,
  }) {
    final pictures = room.pictures;
    if (pictures.isEmpty) {
      final sources = roomPhotoSources(room);
      if (sources.isEmpty) {
        return [_GalleryShot(label: room.name)];
      }
      return [
        for (var index = 0; index < sources.length; index++)
          _shotFromSource(
            sources[index],
            label: '${room.name}, foto ${index + 1}',
            wide: wide,
          ),
      ];
    }
    return [
      for (var index = 0; index < pictures.length; index++)
        _GalleryShot(
          heroBytes: pictures[index].bytesFor(heroFrame),
          thumbBytes: pictures[index].bytesFor(thumbFrame),
          label: '${room.name}, foto ${index + 1}',
        ),
    ];
  }

  _GalleryShot _shotFromSource(
    String source, {
    required String label,
    required bool wide,
  }) {
    if (source.startsWith('https://')) {
      return _GalleryShot(url: source, label: label);
    }
    final asset = realPhotoAsset(source);
    final shown = roomPhotoIsFullPortrait(asset)
        ? asset
        : roomFramedAsset(asset, wide: wide);
    return _GalleryShot(asset: shown, label: label);
  }

  double _thumbWidth(_GalleryShot shot, RoomFrame thumbFrame) {
    if (roomPhotoIsFullPortrait(shot.asset)) {
      return thumbFrame.height * roomFullPortraitAspect(shot.asset);
    }
    return thumbFrame.width.toDouble();
  }

  Future<void> _openPhoto(BuildContext context, _GalleryShot shot) {
    return Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (context) => _RoomPhotoViewer(shot: shot),
      ),
    );
  }

  Widget _shotPhoto(
    _GalleryShot shot, {
    required bool heroFrame,
    String? label,
    BoxFit fit = BoxFit.cover,
  }) {
    final bytes = heroFrame ? shot.heroBytes : shot.thumbBytes;
    final useBytes = bytes != null && bytes.isNotEmpty;
    return ScapePhoto(
      bytes: useBytes ? bytes : null,
      url: useBytes ? '' : shot.url,
      asset: useBytes ? '' : shot.asset,
      fit: fit,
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
    final radius = BorderRadius.circular(16);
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
                    child: _shotPhoto(
                      shot,
                      heroFrame: false,
                      fit: roomPhotoIsFullPortrait(shot.asset)
                          ? BoxFit.contain
                          : BoxFit.cover,
                    ),
                  ),
                  if (selected)
                    Positioned.fill(
                      child: IgnorePointer(
                        key: AppKeys.roomGallerySelected,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: const BorderRadius.all(
                              Radius.circular(16),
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
            const SizedBox(height: 8),
            if (!listing.bookingsOpen) ...[
              Text(
                listing.bookingsClosedLabel,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
            ],
            _priceAndActions(context),
          ],
        ),
      ),
    );
  }

  Widget _priceAndActions(BuildContext context) {
    final room = listing.room;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (room.pricePublished) ...[
          SeatPriceView(priceCents: room.priceCents),
          const SizedBox(height: 12),
        ],
        _actions(context),
      ],
    );
  }

  Widget _actions(BuildContext context) {
    final room = listing.room;
    if (!listing.bookingsOpen) {
      return FilledButton(
        key: AppKeys.roomCreateGroup(room.id),
        onPressed: null,
        child: Text(listing.bookingsClosedLabel),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton(
          key: AppKeys.roomFindGroup(room.id),
          onPressed: () {
            recordBookingClick(venueId: listing.houseId, roomId: room.id);
            context.push('/rooms/${room.id}/groups');
          },
          child: const Text('Achar grupo'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          key: AppKeys.roomCreateGroup(room.id),
          onPressed: () {
            recordBookingClick(venueId: listing.houseId, roomId: room.id);
            context.push('/groups/new?roomId=${room.id}');
          },
          child: const Text('Criar grupo'),
        ),
      ],
    );
  }
}

/// No celular a capa ocupa a largura. No site ela entra em 16:9,
/// com canto arredondado, dentro da coluna.
class _HeroFrame extends StatelessWidget {
  const _HeroFrame({
    required this.wide,
    required this.height,
    required this.child,
    this.portrait = false,
    this.portraitAspect = roomPortraitAspect,
  });

  final bool wide;
  final double height;
  final Widget child;
  final bool portrait;
  final double portraitAspect;

  /// Altura máxima da capa em pé no site, para o texto continuar à vista.
  static const portraitMaxHeight = 560.0;

  @override
  Widget build(BuildContext context) {
    if (portrait && !wide) {
      return AspectRatio(
        aspectRatio: portraitAspect,
        child: SizedBox(key: AppKeys.roomHero, child: child),
      );
    }
    if (!wide) {
      return SizedBox(key: AppKeys.roomHero, height: height, child: child);
    }
    if (portrait) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 8, 0),
        child: Align(
          alignment: Alignment.centerLeft,
          child: LayoutBuilder(
            builder: (context, constraints) {
              var height = portraitMaxHeight;
              var width = height * portraitAspect;
              if (constraints.maxWidth.isFinite &&
                  width > constraints.maxWidth) {
                width = constraints.maxWidth;
                height = width / portraitAspect;
              }
              return SizedBox(
                width: width,
                height: height,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: SizedBox(key: AppKeys.roomHero, child: child),
                ),
              );
            },
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 8, 0),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: SizedBox(key: AppKeys.roomHero, child: child),
        ),
      ),
    );
  }
}

/// Foto inteira em tela cheia. O voltar do Android fecha esta rota.
class _RoomPhotoViewer extends StatelessWidget {
  const _RoomPhotoViewer({required this.shot});

  final _GalleryShot shot;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: AppKeys.roomPhotoViewer,
      backgroundColor: Colors.black,
      body: ColoredBox(
        color: Colors.black,
        child: SafeArea(
          child: Stack(
            fit: StackFit.expand,
            children: [
              const ColoredBox(color: Colors.black),
              LayoutBuilder(
                builder: (context, constraints) {
                  final portrait = roomPhotoIsFullPortrait(shot.asset);
                  var width = constraints.maxWidth;
                  var height = constraints.maxHeight;
                  if (portrait) {
                    final aspect = roomFullPortraitAspect(shot.asset);
                    height = width / aspect;
                    if (height > constraints.maxHeight) {
                      height = constraints.maxHeight;
                      width = height * aspect;
                    }
                  }
                  return Center(
                    child: SizedBox(
                      width: width,
                      height: height,
                      child: ScapePhoto(
                        bytes: shot.heroBytes,
                        url: shot.heroBytes == null || shot.heroBytes!.isEmpty
                            ? shot.url
                            : '',
                        asset: shot.heroBytes == null || shot.heroBytes!.isEmpty
                            ? shot.asset
                            : '',
                        fit: BoxFit.contain,
                        semanticLabel: shot.label,
                      ),
                    ),
                  );
                },
              ),
              Positioned(
                top: 8,
                right: 8,
                child: IconButton(
                  key: AppKeys.roomPhotoClose,
                  tooltip: 'Fechar foto',
                  onPressed: () =>
                      Navigator.of(context, rootNavigator: true).pop(),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: 0.92),
                    foregroundColor: const Color(0xFF1A1A1A),
                    minimumSize: const Size(48, 48),
                    fixedSize: const Size(48, 48),
                  ),
                  icon: const Icon(Icons.close, semanticLabel: 'Fechar foto'),
                ),
              ),
            ],
          ),
        ),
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
