import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/formatting/relative_time.dart';
import 'package:scapematch/core/time/region_time.dart';
import 'package:scapematch/core/sharing/external_url.dart';
import 'package:scapematch/core/sharing/safe_external_url.dart';
import 'package:scapematch/core/ui/app_scaffold.dart';
import 'package:scapematch/core/ui/pull_to_refresh.dart';
import 'package:scapematch/core/ui/scape_back_button.dart';
import 'package:scapematch/core/ui/example_data_banner.dart';
import 'package:scapematch/core/ui/status_views.dart';
import 'package:scapematch/features/analytics/venue_analytics.dart';
import 'package:scapematch/features/catalog/presentation/house_link.dart';
import 'package:scapematch/features/groups/domain/game_type.dart';
import 'package:scapematch/features/news/domain/news_item.dart';
import 'package:scapematch/features/news/presentation/news_artwork.dart';
import 'package:scapematch/features/news/presentation/news_feed_view_model.dart';
import 'package:scapematch/features/news/presentation/news_labels.dart';
import 'package:scapematch/providers/repositories.dart';

class NewsDetailScreen extends ConsumerWidget {
  const NewsDetailScreen({super.key, required this.newsId});

  final String newsId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(newsDetailViewModelProvider(newsId));
    final now = ref.watch(clockProvider).now();

    return AppScaffold(
      desktopMaxWidth: AppScaffold.readingMax,
      appBar: AppBar(leading: ScapeBackButton(), title: Text('Novidade')),
      body: detail.when(
        skipError: true,
        loading: () => const LoadingView(message: 'Carregando a novidade...'),
        error: (error, stackTrace) => ErrorView(
          message: 'Não foi possível abrir a novidade.',
          onRetry: () => ref.invalidate(newsDetailViewModelProvider(newsId)),
        ),
        data: (item) {
          if (item == null) {
            return const EmptyView(
              title: 'Novidade não encontrada',
              message: 'Esse link não aponta para uma notícia de exemplo.',
              icon: Icons.newspaper_outlined,
            );
          }
          return RecordAnalyticsOnce(
            onRecord: () => recordNewsClick(item),
            child: _Detail(item: item, now: now),
          );
        },
      ),
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail({required this.item, required this.now});

  final NewsItem item;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final when = formatRelativeTime(publishedAt: item.publishedAt, now: now);
    final source = newsSourceLabel(item.sourceKind);
    final sourceLink = Uri.tryParse(item.sourceUrl?.trim() ?? '');

    return Consumer(
      builder: (context, ref, _) => PullToRefresh(
        onRefresh: () =>
            reloadProviders(ref, [newsDetailViewModelProvider(item.id).future]),
        child: ListView(
          physics: pullToRefreshPhysics,
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: NewsArtwork(
                image: item.image,
                category: item.category,
                semanticLabel: item.title,
              ),
            ),
            const SizedBox(height: 16),
            HouseLink(
              houseId: item.houseId,
              scope: 'noticia-detalhe-${item.id}',
              label: item.houseName,
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '${item.cityName} · $when · ${formatShortDate(item.publishedAt)} · $source',
            ),
            if (item.startsAt != null || (item.location ?? '').isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                [
                  if (item.startsAt != null) _eventWindow(item),
                  if ((item.location ?? '').isNotEmpty) item.location!,
                ].join(' · '),
                key: const Key('news-event-when'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              GameTypes.labelOf(item.gameType),
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              item.title,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              item.summary,
              style: theme.textTheme.bodyLarge?.copyWith(height: 1.4),
            ),
            if (item.eventUrl != null) ...[
              const SizedBox(height: 16),
              Text(
                'Link da casa ou do evento',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              SelectableText(
                item.eventUrl!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
              if (Uri.tryParse(item.eventUrl!) case final eventLink?
                  when isSafeExternalWebUrl(eventLink)) ...[
                const SizedBox(height: 8),
                OutlinedButton(
                  key: const Key('news-event-link'),
                  onPressed: () => openExternalUrl(eventLink),
                  child: const Text('Abrir página da casa'),
                ),
              ],
            ],
            if (item.sourceUrl != null) ...[
              const SizedBox(height: 16),
              Text(
                'Link de origem',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              SelectableText(
                item.sourceUrl!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
              if (sourceLink != null && isSafeExternalWebUrl(sourceLink)) ...[
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () => openExternalUrl(sourceLink),
                  child: const Text('Abrir link'),
                ),
                const SizedBox(height: 4),
                Text(
                  'Na web o link abre em outra aba. No celular, no app correspondente.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
            const SizedBox(height: 20),
            const ExampleDataBanner(),
          ],
        ),
      ),
    );
  }
}

String _eventWindow(NewsItem item) {
  final start = item.startsAt!;
  final end = item.endsAt;
  String stamp(DateTime value) {
    final wall = RegionTime.current.wallClock(value);
    final day = wall.day.toString().padLeft(2, '0');
    final month = wall.month.toString().padLeft(2, '0');
    final hour = wall.hour.toString().padLeft(2, '0');
    final minute = wall.minute.toString().padLeft(2, '0');
    return '$day/$month/${wall.year} $hour:$minute';
  }

  if (end == null) return stamp(start);
  return '${stamp(start)} a ${stamp(end)}';
}
