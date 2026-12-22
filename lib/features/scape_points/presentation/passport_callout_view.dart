import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/features/scape_points/domain/passport_book.dart';
import 'package:scapematch/features/scape_points/domain/passport_callout.dart';

/// Destaque do passaporte. Some quando a flag está desligada ou não há
/// próximo marco. O texto usa só o progresso que o caderno trouxe.
class PassportCalloutView extends StatelessWidget {
  const PassportCalloutView({super.key, required this.book});

  final PassportBook? book;

  @override
  Widget build(BuildContext context) {
    final book = this.book;
    final line = book == null ? null : passportProgressLine(book);
    if (book == null || line == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      key: const Key('passport-callout'),
      color: const Color(0xFF0F4C4A),
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/account/rewards'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Row(
            children: [
              const Icon(
                Icons.menu_book_outlined,
                color: Color(0xFFE7E1D6),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Passaporte de salas',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: const Color(0xFFF08A4B),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      line,
                      key: const Key('passport-callout-line'),
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: const Color(0xFFE7E1D6),
                        fontWeight: FontWeight.w800,
                        height: 1.25,
                      ),
                    ),
                    if (book.isSample) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Exemplo de passaporte. Estes carimbos não são seus.',
                        key: const Key('passport-callout-sample'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: const Color(0xFFE7E1D6).withValues(alpha: 0.8),
                          height: 1.3,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: scheme.onPrimary),
            ],
          ),
        ),
      ),
    );
  }
}
