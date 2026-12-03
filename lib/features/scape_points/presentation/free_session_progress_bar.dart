import 'package:flutter/material.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/ui/motion.dart';
import 'package:scapematch/features/scape_points/domain/free_session_progress.dart';

/// Cartão, aviso neutro ou nada. Sem meta confirmada não há barra
/// e não há "sala grátis liberada".
class FreeSessionGoalView extends StatelessWidget {
  const FreeSessionGoalView({super.key, required this.points, this.quote});

  final int points;
  final FreeSessionQuote? quote;

  @override
  Widget build(BuildContext context) {
    final quote = this.quote;
    if (quote == null || quote.kind == FreeSessionQuoteKind.empty) {
      return const SizedBox.shrink();
    }
    if (quote.kind == FreeSessionQuoteKind.loading) {
      return const _FreeSessionNote(
        'Vendo a sala mais barata…',
        key: Key('free-session-loading'),
      );
    }
    if (quote.kind == FreeSessionQuoteKind.failed) {
      return const _FreeSessionNote(
        'Não deu para ver o preço da sala mais barata.',
        key: Key('free-session-error'),
      );
    }
    final goal = quote.goalPoints;
    if (goal == null || goal <= 0) return const SizedBox.shrink();
    return FreeSessionProgressBar(points: points, goalPoints: goal);
  }
}

class _FreeSessionNote extends StatelessWidget {
  const _FreeSessionNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        height: 1.35,
      ),
    );
  }
}

class FreeSessionProgressBar extends StatelessWidget {
  const FreeSessionProgressBar({
    super.key,
    required this.points,
    required this.goalPoints,
  });

  /// Pontos disponíveis agora. Pendentes não entram: ainda não pagam sala.
  final int points;

  /// Preço da sala mais barata, já em pontos.
  final int goalPoints;

  @override
  Widget build(BuildContext context) {
    final progress = FreeSessionProgress(
      currentPoints: points,
      goalPoints: goalPoints,
    );
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = theme.extension<ScapeStatusColors>();
    final reached = progress.reached;
    final fill = reached ? (status?.success ?? scheme.primary) : scheme.primary;
    final track = reached
        ? (status?.successContainer ?? scheme.primaryContainer)
        : scheme.primaryContainer;
    final card = reached
        ? (status?.successContainer ?? scheme.surface)
        : scheme.surface;
    final ink = reached
        ? (status?.onSuccessContainer ?? scheme.onSurface)
        : scheme.onSurface;
    final muted = reached
        ? (status?.onSuccessContainer ?? scheme.onSurfaceVariant)
        : scheme.onSurfaceVariant;
    final border = reached
        ? (status?.success ?? scheme.primary)
        : scheme.outlineVariant;
    final animate = scapeAnimationsEnabled(context);

    return Semantics(
      key: const Key('free-session-progress'),
      container: true,
      label: progress.semanticsLabel,
      child: ExcludeSemantics(
        child: Material(
          color: card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: border),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(
                      reached
                          ? Icons.celebration_outlined
                          : Icons.card_giftcard_outlined,
                      size: 20,
                      color: ink,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Sessão grátis',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: ink,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    progress.ratioLabel,
                    key: const Key('free-session-ratio'),
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: ink,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TweenAnimationBuilder<double>(
                  tween: Tween(
                    begin: animate ? 0 : progress.fraction,
                    end: progress.fraction,
                  ),
                  duration: scapeDuration(
                    context,
                    const Duration(milliseconds: 720),
                  ),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, _) {
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        key: const Key('free-session-bar'),
                        value: value,
                        minHeight: 12,
                        backgroundColor: track,
                        color: fill,
                      ),
                    );
                  },
                ),
                const SizedBox(height: 8),
                Text(
                  progress.caption,
                  key: const Key('free-session-caption'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: muted,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
