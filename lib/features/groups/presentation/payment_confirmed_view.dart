import 'package:flutter/material.dart';
import 'package:scapematch/core/formatting/money_format.dart';
import 'package:scapematch/core/formatting/session_format.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/motion.dart';
import 'package:scapematch/core/ui/scape_photo.dart';
import 'package:scapematch/features/growth/domain/next_escape.dart';
import 'package:scapematch/features/scape_points/domain/free_session_progress.dart';
import 'package:scapematch/features/scape_points/domain/scape_wallet.dart';
import 'package:scapematch/features/scape_points/presentation/free_session_progress_bar.dart';

/// Verde do aviso de pagamento. Contraste 4,5:1 com texto branco.
const paymentConfirmedGreen = Color(0xFF15803D);

/// Aviso de sucesso depois que o pagamento cai, no Pix e no cartão.
///
/// [paid] é o pagamento fechado ("Pagamento confirmado!"). Sem [paid] é o
/// cartão autorizado: a vaga está garantida, mas o PagBank só captura quando o
/// grupo fecha, então o texto não diz que está pago.
class PaymentConfirmedView extends StatelessWidget {
  const PaymentConfirmedView({
    super.key,
    required this.paid,
    required this.amountLabel,
    required this.onClose,
    this.viaCard = false,
    this.roomName = '',
    this.houseName = '',
    this.startsAt,
    this.simulatedNotice,
    this.footnote,
    this.closeLabel = 'Ver meu grupo',
    this.onInvite,
    this.availablePoints,
    this.pointsAreSample = false,
    this.freeSessionQuote,
    this.cashbackLine,
    this.nextRooms = const [],
    this.onOpenRoom,
  });

  final bool paid;
  final String amountLabel;
  final VoidCallback onClose;

  /// Pagou no cartão. Só então o texto da reserva cita o cartão.
  final bool viaCard;
  final String roomName;
  final String houseName;
  final DateTime? startsAt;

  /// Texto da demonstração. Nulo no pagamento real.
  final String? simulatedNotice;

  /// Aviso extra, por exemplo "cobra só quando o grupo confirmar".
  final String? footnote;
  final String closeLabel;

  /// Abre o convite que já existe (link e WhatsApp).
  final VoidCallback? onInvite;

  /// Saldo real. Nulo esconde a frase do bolso e a barra.
  final int? availablePoints;
  final bool pointsAreSample;
  final FreeSessionQuote? freeSessionQuote;

  /// Faixa sorteada. Nulo esconde. Nunca promete um percentual fechado.
  final String? cashbackLine;
  final List<NextEscapeRoom> nextRooms;
  final void Function(String roomId)? onOpenRoom;

  String get title => paid ? 'Pagamento confirmado!' : 'Valor reservado';

  String get message => paid
      ? 'Sua sala está paga.'
      : viaCard
      ? 'Cartão aprovado. Sua vaga está garantida.'
      : 'Sua vaga está garantida.';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final room = roomName.trim();
    final house = houseName.trim();
    final when = startsAt;
    final note = simulatedNotice ?? footnote;
    final points = availablePoints;
    final rooms = nextRooms;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
      child: SingleChildScrollView(
        child: Semantics(
          liveRegion: true,
          container: true,
          label: '$title $message',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: _GreenCheck(key: AppKeys.payConfirmedCheck)),
              const SizedBox(height: 18),
              Text(
                title,
                key: AppKeys.payConfirmedTitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 18),
              DecoratedBox(
                key: AppKeys.payConfirmedSummary,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (room.isNotEmpty)
                        _SummaryRow(
                          icon: Icons.meeting_room_outlined,
                          text: house.isEmpty ? room : '$room · $house',
                          strong: true,
                        ),
                      if (when != null)
                        _SummaryRow(
                          icon: Icons.event_outlined,
                          text: formatSession(when),
                        ),
                      _SummaryRow(
                        icon: Icons.payments_outlined,
                        text: paid
                            ? 'Pago: $amountLabel'
                            : 'Reservado: $amountLabel',
                      ),
                    ],
                  ),
                ),
              ),
              if (note != null && note.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  note,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
              ],
              if (cashbackLine != null && cashbackLine!.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  cashbackLine!,
                  key: AppKeys.payCashbackRange,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(height: 1.35),
                ),
              ],
              if (points != null && freeSessionQuote != null) ...[
                const SizedBox(height: 12),
                FreeSessionGoalView(points: points, quote: freeSessionQuote),
              ],
              const SizedBox(height: 18),
              FilledButton(
                key: AppKeys.payDone,
                onPressed: onClose,
                child: Text(closeLabel),
              ),
              if (onInvite != null) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  key: const Key('pay-invite-someone'),
                  onPressed: onInvite,
                  icon: const Icon(Icons.chat_outlined),
                  label: const Text('Chamar alguém para o grupo'),
                ),
              ],
              if (rooms.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text(
                  'Ver salas para a próxima fuga',
                  key: const Key('next-escape-title'),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (points != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Você tem ${formatPoints(points)} pontos no bolso.',
                    key: const Key('points-in-pocket'),
                  ),
                  if (pointsAreSample)
                    Text(
                      'Números de exemplo. Nada aqui é uma carteira real.',
                      key: const Key('points-in-pocket-sample'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
                const SizedBox(height: 8),
                for (final pick in rooms.take(3))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _NextRoomTile(
                      room: pick,
                      onTap: onOpenRoom == null
                          ? null
                          : () => onOpenRoom!(pick.roomId),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _NextRoomTile extends StatelessWidget {
  const _NextRoomTile({required this.room, required this.onTap});

  final NextEscapeRoom room;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      key: Key('next-escape-${room.roomId}'),
      color: theme.colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Row(
          children: [
            if (room.coverAsset.isNotEmpty || room.coverUrl.isNotEmpty)
              SizedBox(
                width: 72,
                height: 72,
                child: ScapePhoto(
                  asset: room.coverAsset,
                  url: room.coverUrl,
                  semanticLabel: room.name,
                ),
              ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      room.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      room.houseName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(formatPrice(room.priceCents)),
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

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.icon,
    required this.text,
    this.strong = false,
  });

  final IconData icon;
  final String text;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// V verde grande. Entra com um pulo curto e um anel que abre e some.
class _GreenCheck extends StatelessWidget {
  const _GreenCheck({super.key});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: scapeDuration(context, const Duration(milliseconds: 650)),
      curve: Curves.easeOutCubic,
      builder: (context, t, _) {
        final pop = Curves.easeOutBack.transform(t.clamp(0.0, 1.0));
        final ring = Curves.easeOut.transform(t.clamp(0.0, 1.0));
        return SizedBox(
          width: 132,
          height: 132,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Opacity(
                opacity: (1 - ring).clamp(0.0, 1.0) * 0.45,
                child: Container(
                  width: 96 + 36 * ring,
                  height: 96 + 36 * ring,
                  decoration: const BoxDecoration(
                    color: paymentConfirmedGreen,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              Transform.scale(
                scale: 0.4 + 0.6 * pop,
                child: Container(
                  width: 96,
                  height: 96,
                  decoration: const BoxDecoration(
                    color: paymentConfirmedGreen,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    size: 64,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Abre o aviso sozinho, para o Pix que cai depois de a folha fechar.
Future<void> showPaymentConfirmed(
  BuildContext context, {
  required String amountLabel,
  String roomName = '',
  String houseName = '',
  DateTime? startsAt,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    barrierColor: Colors.black.withValues(alpha: 0.48),
    backgroundColor: Theme.of(context).colorScheme.surface,
    builder: (sheetContext) {
      return PaymentConfirmedView(
        key: AppKeys.payConfirmed,
        paid: true,
        amountLabel: amountLabel,
        roomName: roomName,
        houseName: houseName,
        startsAt: startsAt,
        onClose: () => Navigator.of(sheetContext).pop(),
      );
    },
  );
}
