import 'package:flutter/material.dart';
import 'package:scapematch/core/formatting/money_format.dart';
import 'package:scapematch/core/formatting/session_format.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/min_tap_target.dart';
import 'package:scapematch/core/imaging/room_banner.dart';
import 'package:scapematch/core/imaging/stock_photo.dart';
import 'package:scapematch/core/ui/capped_decode.dart';
import 'package:scapematch/core/ui/capped_network.dart';
import 'package:scapematch/features/catalog/presentation/room_labels.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/domain/participant.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';

/// Fundo do placeholder. Cinza quente mais claro em que o ícone branco
/// ainda passa de 4,5:1. O creme `#E7E1D6` deixaria o ícone invisível.
const myGroupPlaceholderFill = Color(0xFF7A756F);

/// Ícone branco, no papel do boneco do WhatsApp.
const myGroupPlaceholderIcon = Color(0xFFFFFFFF);

/// Altura da capa. No celular segue 16:9. No desktop a faixa para em 200
/// para o cartão de duas colunas não virar um pôster.
double myGroupCoverHeight(double width) {
  final wide = width >= 520;
  final raw = wide ? width / 2.35 : width * 9 / 16;
  final min = wide ? 140.0 : 132.0;
  final max = wide ? 200.0 : 210.0;
  return raw.clamp(min, max);
}

/// Foto real da sala: URL https assinada ou arquivo oficial `assets/`.
///
/// Imagem genérica de tema não entra. Sem foto cadastrada o cartão usa o
/// placeholder.
String myGroupRoomPhoto(Group group) {
  if (group.photoPaths.isNotEmpty) {
    final first = group.photoPaths.first;
    if (first.startsWith('https://')) return first;
    return roomLandscapeAsset(first);
  }
  for (final url in group.photoUrls) {
    if (url.startsWith('https://')) return url;
    final local = realPhotoAsset(url);
    if (local.isNotEmpty) return local;
  }
  for (final asset in group.photoAssets) {
    final local = realPhotoAsset(asset);
    if (local.isNotEmpty) return roomLandscapeAsset(local);
  }
  return roomLandscapeAsset(group.coverAsset);
}

/// Cartão de Meus grupos (Próximos, Passados e Cancelados).
class MyGroupCard extends StatelessWidget {
  const MyGroupCard({
    super.key,
    required this.group,
    required this.member,
    required this.onTap,
    required this.onInvite,
    required this.onHouse,
    this.onReview,
  });

  final Group group;
  final Participant? member;
  final VoidCallback onTap;
  final VoidCallback onInvite;
  final VoidCallback onHouse;
  final VoidCallback? onReview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final refund = member == null
        ? null
        : GroupMessages.refundLabel(
            member!,
            hours: GroupMessages.cancelHours(group.cancelWindow),
          );
    final attendance = member == null
        ? null
        : GroupMessages.attendanceLabel(member!.attendance);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: AppKeys.groupCard(group.id),
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MyGroupCover(group: group),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    group.roomName,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(formatSession(group.startsAt)),
                  const SizedBox(height: 8),
                  Text('${formatPrice(group.priceCents)} por pessoa'),
                  const SizedBox(height: 10),
                  _HouseButton(
                    houseId: group.houseId,
                    scope: 'meus-${group.id}',
                    label: '${group.houseName} · ${group.cityName}',
                    onPressed: onHouse,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    GroupMessages.shareProgress(
                      closed: group.isFull && !group.isCancelled,
                      paid: group.paidSeats,
                      reserved: group.reservedSeats,
                      seated: group.seatedCount,
                    ),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  if (member != null && member!.occupiesSeat) ...[
                    const SizedBox(height: 4),
                    Text(GroupMessages.yourShare(member!.payment)),
                  ],
                  if (attendance != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      attendance,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                  if (refund != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      refund,
                      key: AppKeys.refundStatus,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                  if (group.isCancelled) ...[
                    const SizedBox(height: 4),
                    const Text(
                      'Grupo cancelado',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                  OverflowHitBox(
                    child: Wrap(
                      spacing: 8,
                      children: [
                        MinTapTarget(
                          child: TextButton(
                            key: AppKeys.inviteOnCard(group.id),
                            onPressed: onInvite,
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: const Text('Convidar'),
                          ),
                        ),
                        if (onReview != null)
                          MinTapTarget(
                            child: TextButton(
                              key: AppKeys.reviewInvite(group.id),
                              onPressed: onReview,
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: const Text('Avaliar'),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class MyGroupCover extends StatelessWidget {
  const MyGroupCover({super.key, required this.group});

  final Group group;

  @override
  Widget build(BuildContext context) {
    final photo = myGroupRoomPhoto(group);
    return LayoutBuilder(
      builder: (context, constraints) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: SizedBox(
            key: Key('my-group-cover-${group.id}'),
            height: myGroupCoverHeight(constraints.maxWidth),
            width: double.infinity,
            child: photo.isEmpty
                ? MyGroupCoverFallback(
                    groupId: group.id,
                    roomName: group.roomName,
                  )
                : _RoomPhoto(
                    groupId: group.id,
                    url: photo,
                    roomName: group.roomName,
                  ),
          ),
        );
      },
    );
  }
}

class MyGroupCoverFallback extends StatelessWidget {
  const MyGroupCoverFallback({
    super.key,
    required this.groupId,
    required this.roomName,
  });

  final String groupId;
  final String roomName;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Sala $roomName sem foto',
      child: ColoredBox(
        key: Key('my-group-cover-fallback-$groupId'),
        color: myGroupPlaceholderFill,
        child: const Center(
          child: Icon(
            Icons.meeting_room,
            color: myGroupPlaceholderIcon,
            size: 64,
          ),
        ),
      ),
    );
  }
}

class _RoomPhoto extends StatelessWidget {
  const _RoomPhoto({
    required this.groupId,
    required this.url,
    required this.roomName,
  });

  final String groupId;
  final String url;
  final String roomName;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(
          color: roomPhotoKeepsFullBanner(url)
              ? const Color(0xFF000000)
              : myGroupPlaceholderFill,
          child: roomPhotoKeepsFullBanner(url)
              ? const SizedBox.expand()
              : const Center(
                  child: Icon(
                    Icons.meeting_room,
                    color: myGroupPlaceholderIcon,
                    size: 64,
                  ),
                ),
        ),
        Image(
          image: url.startsWith('https://')
              ? cappedNetworkImage(url)
              : CappedAssetImage(url),
          fit: roomPhotoKeepsFullBanner(url) ? BoxFit.contain : BoxFit.cover,
          semanticLabel: 'Foto da sala $roomName',
          errorBuilder: (context, error, stackTrace) {
            return MyGroupCoverFallback(groupId: groupId, roomName: roomName);
          },
          frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
            if (wasSynchronouslyLoaded || frame != null) return child;
            return const SizedBox.shrink();
          },
        ),
      ],
    );
  }
}

class _HouseButton extends StatelessWidget {
  const _HouseButton({
    required this.houseId,
    required this.scope,
    required this.label,
    required this.onPressed,
  });

  final String houseId;
  final String scope;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final fill = dark ? const Color(0xFF161513) : const Color(0xFFE7E1D6);
    final ink = dark ? const Color(0xFFE7E1D6) : const Color(0xFF161513);
    final line = dark ? const Color(0xFFE7E1D6) : const Color(0xFF0F4C4A);
    final style = theme.textTheme.bodyMedium?.copyWith(
      color: ink,
      fontWeight: FontWeight.w700,
      height: 1.25,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        const padH = 12.0;
        const iconSize = 18.0;
        const gap = 8.0;
        final maxText = (constraints.maxWidth - padH * 2 - iconSize - gap)
            .clamp(48.0, constraints.maxWidth);
        final painter = TextPainter(
          text: TextSpan(text: label, style: style),
          maxLines: 2,
          textDirection: Directionality.of(context),
          ellipsis: '…',
        )..layout(maxWidth: maxText);
        final textWidth = painter.width;
        painter.dispose();
        return Align(
          alignment: Alignment.centerLeft,
          child: DecoratedBox(
            key: AppKeys.houseLink(scope, houseId),
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: line, width: 1.5),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onPressed,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: padH,
                    vertical: 16,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.storefront_outlined,
                        size: iconSize,
                        color: line,
                      ),
                      const SizedBox(width: gap),
                      SizedBox(
                        width: textWidth,
                        child: Text(
                          label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: style,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
