import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/core/ui/person_avatar.dart';
import 'package:scapematch/features/reviews/presentation/review_stars.dart';

/// Comentários da sala. Na demonstração, exemplos coerentes com a média.
/// No app real, a lista vem de `room_public_reviews` e, se a função ainda
/// não foi aplicada, de `room_review_comments`.
class RoomReviewsSection extends ConsumerWidget {
  const RoomReviewsSection({super.key, required this.room, this.preview});

  final EscapeRoom room;

  /// Quando preenchido, a seção não chama o servidor.
  final List<PublicReviewComment>? preview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rating = room.rating;
    if (rating == null || !room.hasRating) {
      return const SizedBox.shrink();
    }
    final comments = preview ??
        (!scapeUsesLiveBackend ? sampleRoomReviews(room) : null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Avaliações',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        ReviewOverallLine(
          key: const Key('room-rating-line'),
          average: rating.average,
          count: rating.count,
        ),
        const SizedBox(height: 12),
        if (comments != null)
          RoomReviewList(comments: comments)
        else
          _LiveReviews(roomId: room.id),
      ],
    );
  }
}

class RoomReviewList extends StatelessWidget {
  const RoomReviewList({super.key, required this.comments});

  final List<PublicReviewComment> comments;

  @override
  Widget build(BuildContext context) {
    if (comments.isEmpty) {
      return const Text(
        'A média já conta as notas. O comentário aparece quando alguém escreve.',
      );
    }
    final theme = Theme.of(context);
    return Column(
      children: [
        for (final comment in comments) ...[
          _ReviewTile(comment: comment, theme: theme),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _ReviewTile extends StatelessWidget {
  const _ReviewTile({required this.comment, required this.theme});

  final PublicReviewComment comment;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final scheme = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                UserAvatar(
                  name: comment.firstName,
                  radius: 16,
                  imageUrl: comment.avatarUrl,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    comment.firstName,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                ReviewStars(average: comment.overall, size: 16),
              ],
            ),
            if (comment.body.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(comment.body, style: theme.textTheme.bodyMedium),
            ],
            if (comment.reply != null && comment.reply!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Resposta da casa',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(comment.reply!, style: theme.textTheme.bodyMedium),
            ],
          ],
        ),
      ),
    );
  }
}

class _LiveReviews extends StatefulWidget {
  const _LiveReviews({required this.roomId});

  final String roomId;

  @override
  State<_LiveReviews> createState() => _LiveReviewsState();
}

class _LiveReviewsState extends State<_LiveReviews> {
  late final Future<List<PublicReviewComment>> _future = _load();

  Future<List<PublicReviewComment>> _load() async {
    try {
      return await _call('room_public_reviews');
    } on Object {
      return _call('room_review_comments');
    }
  }

  Future<List<PublicReviewComment>> _call(String name) async {
    final raw = await scapeSupabase.rpc(
      name,
      params: {'p_room_id': widget.roomId, 'p_limit': 20, 'p_offset': 0},
    );
    if (raw is! List) return const [];
    return [
      for (final row in raw)
        if (row is Map) reviewFromPublicRow(Map<String, dynamic>.from(row)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<PublicReviewComment>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return const Text('Não foi possível carregar as avaliações.');
        }
        return RoomReviewList(comments: snapshot.data ?? const []);
      },
    );
  }
}

PublicReviewComment reviewFromPublicRow(Map<String, dynamic> row) {
  final overall = row['overall'];
  return PublicReviewComment(
    id: row['id']?.toString() ?? '',
    firstName: row['first_name']?.toString() ?? '',
    body: row['comment']?.toString() ?? '',
    overall: overall is num ? overall.toDouble() : 0,
    reply: row['reply']?.toString(),
    avatarUrl: _https(row['avatar_url']),
  );
}

String? _https(Object? raw) {
  final value = raw?.toString().trim() ?? '';
  if (value.startsWith('https://')) return value;
  return null;
}

/// Três comentários cuja média fica perto da nota da sala.
List<PublicReviewComment> sampleRoomReviews(EscapeRoom room) {
  final rating = room.rating;
  if (rating == null || rating.count <= 0) return const [];
  final rounded = rating.average.round().clamp(1, 5);
  final scores = <double>[
    rounded.toDouble(),
    (rounded - 1).clamp(1, 5).toDouble(),
    rating.average.clamp(1, 5).toDouble(),
  ];
  const names = ['Ana', 'Caio', 'Marina'];
  const lines = [
    'A sala entrega o que promete. Voltaria.',
    'Os enigmas pedem conversa. O atendimento foi atento.',
    'Cenário caprichado e tempo justo para o grupo.',
  ];
  return [
    for (var index = 0; index < names.length; index++)
      PublicReviewComment(
        id: '${room.id}-review-$index',
        firstName: names[index],
        body: lines[index],
        overall: scores[index],
      ),
  ];
}
