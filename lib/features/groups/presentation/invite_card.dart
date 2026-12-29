import 'package:flutter/material.dart';
import 'package:scapematch/core/formatting/session_format.dart';
import 'package:scapematch/core/ui/scape_photo.dart';
import 'package:scapematch/features/catalog/presentation/house_link.dart';
import 'package:scapematch/features/catalog/presentation/room_labels.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/presentation/group_room_photos.dart';

/// Cartão visual do convite. [withPhoto] é o cartão que vira PNG.
class InviteCard extends StatelessWidget {
  const InviteCard({super.key, required this.group, this.withPhoto = false});

  final Group group;

  /// Foto, marca e o endereço do app. A página do convite usa o cartão
  /// curto para o botão de participar continuar na primeira tela.
  final bool withPhoto;

  @override
  Widget build(BuildContext context) {
    if (!withPhoto) return _CompactCard(group: group);
    return _PosterCard(group: group);
  }
}

class _CompactCard extends StatelessWidget {
  const _CompactCard({required this.group});

  final Group group;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final open = group.openSeats;
    final spots = open == 1 ? '1 vaga restante' : '$open vagas restantes';
    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: scheme.primary,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Text(
              'EscapeMatch',
              style: theme.textTheme.titleMedium?.copyWith(
                color: scheme.onPrimary,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  group.roomName,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                HouseLink(
                  houseId: group.houseId,
                  scope: 'cartao-convite-${group.id}',
                  label: '${group.houseName} · ${group.cityName}',
                  maxLines: 2,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Text(formatSession(group.startsAt)),
                const SizedBox(height: 4),
                Text(
                  spots,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: scheme.secondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PosterCard extends StatelessWidget {
  const _PosterCard({required this.group});

  final Group group;

  @override
  Widget build(BuildContext context) {
    final open = group.openSeats;
    final spots = open == 1 ? '1 vaga restante' : '$open vagas restantes';
    final photo =
        groupCoverAsset(group).isNotEmpty || group.coverUrl.isNotEmpty;
    return Material(
      color: const Color(0xFFE7E1D6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const ColoredBox(
            color: Color(0xFF0F4C4A),
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'EscapeMatch',
                      style: TextStyle(
                        color: Color(0xFFE7E1D6),
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Text(
                    'app.escapematch.com.br',
                    key: Key('invite-card-host'),
                    style: TextStyle(
                      color: Color(0xFFE7E1D6),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (photo)
            SizedBox(
              height: 168,
              child: ScapePhoto(
                asset: roomLandscapeAsset(groupCoverAsset(group)),
                url: group.coverUrl,
                semanticLabel: group.roomName,
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  group.roomName,
                  style: const TextStyle(
                    color: Color(0xFF161513),
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${group.houseName} · ${group.cityName}',
                  style: const TextStyle(
                    color: Color(0xFF161513),
                    fontSize: 14,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  formatSession(group.startsAt),
                  style: const TextStyle(
                    color: Color(0xFF161513),
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  spots,
                  key: const Key('invite-card-spots'),
                  style: const TextStyle(
                    color: Color(0xFFF08A4B),
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
