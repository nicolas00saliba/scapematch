import 'package:flutter/material.dart';
import 'package:scapematch/core/formatting/relative_time.dart';
import 'package:scapematch/core/time/region_time.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/motion.dart';
import 'package:scapematch/features/catalog/presentation/house_link.dart';
import 'package:scapematch/features/news/domain/news_item.dart';
import 'package:scapematch/features/news/presentation/news_artwork.dart';
import 'package:scapematch/features/news/presentation/news_labels.dart';

/// Cartão do feed: imagem, selo, casa, tempo, título e resumo curto.
class NewsCard extends StatelessWidget {
  const NewsCard({
    super.key,
    required this.item,
    required this.now,
    required this.onTap,
  });

  final NewsItem item;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final when = formatRelativeTime(publishedAt: item.publishedAt, now: now);
    final source = newsSourceLabel(item.sourceKind);

    final houseStyle = theme.textTheme.labelLarge?.copyWith(
      color: scheme.primary,
      fontWeight: FontWeight.w800,
    );
    return PressableScale(
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              button: true,
              identifier: 'news-card-${item.id}',
              label:
                  '${newsCategoryLabel(item.category)}. ${item.title}. ${item.houseName}. $when.',
              excludeSemantics: true,
              child: InkWell(
                key: AppKeys.newsCard(item.id),
                onTap: onTap,
                child: NewsArtwork(
                  image: item.image,
                  category: item.category,
                  semanticLabel: item.title,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
              child: HouseLink(
                houseId: item.houseId,
                scope: 'noticia-${item.id}',
                label: item.houseName,
                style: houseStyle,
              ),
            ),
            InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (item.startsAt != null ||
                        (item.location ?? '').isNotEmpty)
                      Text(
                        [
                          if (item.startsAt != null) _eventWhen(item),
                          if ((item.location ?? '').isNotEmpty) item.location!,
                        ].join(' · '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    Text(
                      '$when · $source',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.summary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _eventWhen(NewsItem item) {
  final start = item.startsAt!;
  final end = item.endsAt;
  String day(DateTime value) {
    final wall = RegionTime.current.wallClock(value);
    return '${wall.day.toString().padLeft(2, '0')}/${wall.month.toString().padLeft(2, '0')}/${wall.year}';
  }
  if (end == null) return day(start);
  if (day(start) == day(end)) return day(start);
  return '${day(start)} a ${day(end)}';
}
