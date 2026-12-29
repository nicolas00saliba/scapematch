import 'package:flutter/material.dart';
import 'package:scapematch/core/formatting/session_format.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/min_tap_target.dart';
import 'package:scapematch/core/ui/motion.dart';
import 'package:scapematch/core/ui/scape_photo.dart';
import 'package:scapematch/features/catalog/presentation/house_link.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/domain/one_seat_call.dart';
import 'package:scapematch/features/groups/domain/participant.dart';
import 'package:scapematch/features/groups/presentation/group_room_photos.dart';
import 'package:scapematch/features/groups/presentation/group_seat_facts.dart';
import 'package:scapematch/features/groups/presentation/seat_face.dart';

/// Voo da capa: do cartão do grupo até a tela do grupo.
///
/// Não usa a tag da sala. As duas capas podem estar na mesma Home.
String groupHeroTag(String groupId) => 'group-cover-$groupId';

/// Largura da capa no celular e nas listas.
const groupCardCoverWidth = 112.0;

/// Capa da grade da Home no site: estreita, para quatro colunas.
const groupCardDenseCoverWidth = 64.0;

class GroupCard extends StatelessWidget {
  const GroupCard({
    super.key,
    required this.group,
    required this.onTap,
    required this.now,
    this.onInvite,
    this.dense = false,
    this.friendInside = false,
  });

  final Group group;
  final VoidCallback onTap;

  /// Relógio da tela. O cartão não muda o texto quando a sessão já começou.
  final DateTime now;
  final VoidCallback? onInvite;

  /// Grade da Home no site: capa menor e só nome, local, data,
  /// vagas e Convidar.
  final bool dense;

  /// Verdadeiro quando alguém sentado é amigo de quem está olhando.
  final bool friendInside;

  @override
  Widget build(BuildContext context) {
    assert(now.millisecondsSinceEpoch >= 0);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final seated = [
      for (final person in group.participants)
        if (person.occupiesSeat) person,
    ];
    final oneSeat = oneSeatCallFor(group, now);
    final coverWidth = dense ? groupCardDenseCoverWidth : groupCardCoverWidth;
    final pad = dense
        ? const EdgeInsets.fromLTRB(8, 0, 8, 0)
        : const EdgeInsets.fromLTRB(14, 14, 14, 16);
    final titleGap = dense ? 0.0 : 4.0;
    final blockGap = dense ? 0.0 : 8.0;

    return PressableScale(
      child: Semantics(
        identifier: 'group-card-${group.id}',
        explicitChildNodes: true,
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: AppKeys.groupCard(group.id),
            onTap: onTap,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  HeroMode(
                    enabled: scapeAnimationsEnabled(context),
                    child: Hero(
                      tag: groupHeroTag(group.id),
                      child: Material(
                        type: MaterialType.transparency,
                        child: SizedBox(
                          width: coverWidth,
                          child: ScapePhoto(
                            asset: groupCardCover(group).asset,
                            url: groupCardCover(group).url,
                            semanticLabel: group.roomName,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: pad,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (friendInside) ...[
                            _FriendBadge(groupId: group.id, dense: dense),
                            SizedBox(height: titleGap),
                          ],
                          Text(
                            group.roomName,
                            maxLines: dense ? 1 : 2,
                            overflow: TextOverflow.ellipsis,
                            style:
                                (dense
                                        ? theme.textTheme.titleSmall
                                        : theme.textTheme.titleMedium)
                                    ?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      height: dense ? 1.0 : null,
                                    ),
                          ),
                          SizedBox(height: titleGap),
                          if (!dense) ...[
                            _StatusPill(group: group, dense: dense),
                            const SizedBox(height: 2),
                          ],
                          HouseLink(
                            houseId: group.houseId,
                            scope: 'grupo-${group.id}',
                            label: '${group.houseName} · ${group.neighborhood}',
                            maxLines: dense ? 1 : 2,
                            style:
                                (dense
                                        ? theme.textTheme.bodySmall
                                        : theme.textTheme.bodyMedium)
                                    ?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      height: dense ? 1.2 : null,
                                    ),
                          ),
                          SizedBox(height: blockGap),
                          Row(
                            children: [
                              Icon(
                                Icons.schedule,
                                size: dense ? 12 : 16,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  formatSession(group.startsAt),
                                  maxLines: dense ? 1 : null,
                                  overflow: dense
                                      ? TextOverflow.ellipsis
                                      : null,
                                  style: dense
                                      ? theme.textTheme.bodySmall?.copyWith(
                                          height: 1,
                                        )
                                      : null,
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: blockGap),
                          GroupSeatFacts(
                            group: group,
                            compact: true,
                            dense: dense,
                            hideStatusLine: oneSeat != null,
                          ),
                          _OneSeatBanner(
                            group: group,
                            now: now,
                            dense: dense,
                            onPressed: onTap,
                          ),
                          if (!dense) ...[
                            const SizedBox(height: 6),
                            _AvatarRow(
                              people: seated,
                              filled: group.filledSpots,
                              dense: dense,
                            ),
                          ],
                          if (onInvite != null)
                            OverflowHitBox(
                              child: MinTapTarget(
                                child: TextButton(
                                  key: AppKeys.inviteOnCard(group.id),
                                  onPressed: onInvite,
                                  style: TextButton.styleFrom(
                                    foregroundColor: scheme.secondary,
                                    visualDensity: VisualDensity.compact,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    minimumSize: dense
                                        ? const Size(48, 24)
                                        : null,
                                    padding: dense
                                        ? const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          )
                                        : null,
                                  ),
                                  child: const Text('Convidar'),
                                ),
                              ),
                            ),
                        ],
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
}

class _FriendBadge extends StatelessWidget {
  const _FriendBadge({required this.groupId, required this.dense});

  final String groupId;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        key: AppKeys.friendBadge(groupId),
        padding: EdgeInsets.symmetric(
          horizontal: dense ? 6 : 8,
          vertical: dense ? 1 : 2,
        ),
        decoration: BoxDecoration(
          color: scheme.secondaryContainer,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          'Tem amigo',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: scheme.onSecondaryContainer,
            fontWeight: FontWeight.w800,
            fontSize: dense ? 10 : null,
          ),
        ),
      ),
    );
  }
}

class _AvatarRow extends StatelessWidget {
  const _AvatarRow({
    required this.people,
    required this.filled,
    required this.dense,
  });

  final List<Participant> people;
  final int filled;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shown = people.take(4).toList();
    final extra = people.length - shown.length;
    final radius = dense ? 12.0 : 14.0;
    final step = dense ? 16.0 : 18.0;
    final size = radius * 2;
    return Row(
      children: [
        if (shown.isNotEmpty)
          SizedBox(
            width: size + (shown.length - 1) * step + (extra > 0 ? step : 0),
            height: size,
            child: Stack(
              children: [
                for (var index = 0; index < shown.length; index++)
                  Positioned(
                    left: index * step,
                    child: StaggerIn(
                      index: index,
                      child: _Avatar(person: shown[index], radius: radius),
                    ),
                  ),
                if (extra > 0)
                  Positioned(
                    left: shown.length * step,
                    child: CircleAvatar(
                      radius: radius,
                      backgroundColor: scheme.secondaryContainer,
                      child: Text(
                        '+$extra',
                        style: TextStyle(
                          fontSize: dense ? 9 : 10,
                          fontWeight: FontWeight.w800,
                          color: scheme.onSecondaryContainer,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(width: 8),
        AnimatedCount(
          value: filled,
          style: Theme.of(context).textTheme.labelLarge
              ?.copyWith(fontWeight: FontWeight.w800, color: scheme.primary),
        ),
      ],
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.person, required this.radius});

  final Participant person;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return SeatFace(person: person, radius: radius);
  }
}

class _OneSeatBanner extends StatelessWidget {
  const _OneSeatBanner({
    required this.group,
    required this.now,
    required this.dense,
    required this.onPressed,
  });

  final Group group;
  final DateTime now;
  final bool dense;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final call = oneSeatCallFor(group, now);
    if (call == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    // A fileira da Home no site já encosta na dobra de 720 px. O box
    // com prazo e botão soma mais de 100 px e, depois das 20:00, a
    // sessão de exemplo muda e um grupo a uma vaga entra nessa fileira.
    // O selo fica na linha do status que ele substitui. O toque no
    // cartão abre o grupo.
    if (dense) {
      // O mesmo par do botão "Garantir a última vaga". Laranja sobre
      // petróleo fica em 3,92:1, abaixo dos 4,5:1 do texto pequeno.
      const background = Color(0xFFF08A4B);
      const ink = Color(0xFF161513);
      return DecoratedBox(
        key: Key('one-seat-${group.id}'),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text(
            OneSeatCall.badge,
            key: Key('one-seat-badge-${group.id}'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: ink,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.2,
              height: 1.05,
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        key: Key('one-seat-${group.id}'),
        color: const Color(0xFF0F4C4A),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFFF08A4B),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  OneSeatCall.badge,
                  key: Key('one-seat-badge-${group.id}'),
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: const Color(0xFF161513),
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                call.deadline,
                key: Key('one-seat-deadline-${group.id}'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: const Color(0xFFE7E1D6),
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 8),
              MinTapTarget(
                child: FilledButton(
                  key: Key('one-seat-join-${group.id}'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFF08A4B),
                    foregroundColor: const Color(0xFF161513),
                    minimumSize: const Size.fromHeight(44),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    textStyle: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  onPressed: onPressed,
                  child: const Text(OneSeatCall.button),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.group, required this.dense});

  final Group group;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (label, background, foreground, border) = switch ((
      group.isFull,
      group.isAlmostFull,
    )) {
      (true, _) => (
        'Lotado',
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
        scheme.outline,
      ),
      (false, true) => (
        'Quase cheio',
        scheme.tertiary,
        scheme.onTertiary,
        scheme.onTertiary,
      ),
      _ => (
        'Aberto',
        scheme.primaryContainer,
        scheme.onPrimaryContainer,
        scheme.primaryContainer,
      ),
    };

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 8 : 10,
        vertical: dense ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: border),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: foreground,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }
}
