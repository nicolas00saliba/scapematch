import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:scapematch/core/formatting/money_format.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/core/formatting/session_format.dart';
import 'package:scapematch/core/sharing/save_bytes.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/groups/domain/checkin_pass.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/domain/participant.dart';
import 'package:scapematch/features/groups/presentation/checkin_pass_provider.dart';

const checkinInk = Color(0xFF161513);
const checkinPaper = Color(0xFFE7E1D6);
const checkinTeal = Color(0xFF0F4C4A);
const checkinAccent = Color(0xFFF08A4B);

class CheckinPassCard extends ConsumerWidget {
  const CheckinPassCard({
    super.key,
    required this.group,
    required this.seat,
    this.preview,
  });

  final Group group;
  final Participant seat;

  /// Preenche a tela nos testes, sem ir ao banco.
  final CheckinPass? preview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preview = this.preview;
    if (preview != null) {
      return CheckinPassView(group: group, seat: seat, pass: preview);
    }
    final loaded = ref.watch(checkinPassProvider(group.id));
    return loaded.when(
      loading: () => const _TicketShell(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 28),
          child: Center(child: CircularProgressIndicator()),
        ),
      ),
      error: (error, stackTrace) => const _TicketShell(
        child: Text('Não foi possível abrir o check-in.'),
      ),
      data: (pass) => CheckinPassView(group: group, seat: seat, pass: pass),
    );
  }
}

class CheckinPassView extends StatelessWidget {
  const CheckinPassView({
    super.key,
    required this.group,
    required this.seat,
    required this.pass,
  });

  final Group group;
  final Participant seat;
  final CheckinPass pass;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final checked = pass.status == CheckinPassStatus.checkedIn || pass.checkedIn;
    return _TicketShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'SUA RESERVA',
            style: TextStyle(
              color: checkinAccent,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Check-in',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: checkinInk,
            ),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: _StatusPill(
              label: checkinPassStatusLabel(
                checked && pass.showsCode
                    ? CheckinPassStatus.checkedIn
                    : pass.status,
              ),
              done: checked && pass.showsCode,
            ),
          ),
          if (pass.showsCode) ...[
            const SizedBox(height: 16),
            Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: checkinPaper,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: QrImageView(
                    key: AppKeys.checkinQr,
                    data: pass.payload!,
                    size: 210,
                    backgroundColor: checkinPaper,
                    eyeStyle: const QrEyeStyle(
                      eyeShape: QrEyeShape.square,
                      color: checkinInk,
                    ),
                    dataModuleStyle: const QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.square,
                      color: checkinInk,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Apresente este código na casa para fazer o check-in.',
              key: AppKeys.checkinHint,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: checkinInk,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Código de apoio',
              style: theme.textTheme.labelLarge?.copyWith(
                color: const Color(0xFF4A5B57),
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            DecoratedBox(
              decoration: BoxDecoration(
                color: checkinPaper,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        pass.shortCode!,
                        key: AppKeys.checkinShortCode,
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: checkinInk,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 3,
                        ),
                      ),
                    ),
                    IconButton(
                      key: AppKeys.checkinCopy,
                      tooltip: 'Copiar código',
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(text: pass.shortCode!),
                        );
                        if (!context.mounted) {
                          return;
                        }
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Código copiado.')),
                        );
                      },
                      icon: const Icon(Icons.copy, color: checkinTeal),
                    ),
                  ],
                ),
              ),
            ),
          ] else if (pass.message != null) ...[
            const SizedBox(height: 8),
            Text(pass.message!),
          ],
          const SizedBox(height: 16),
          const Text(
            'Detalhes da sessão',
            style: TextStyle(
              color: checkinTeal,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          _Detail(label: 'Sala', value: group.roomName),
          _Detail(label: 'Casa', value: group.houseName),
          _Detail(label: 'Quando', value: formatSession(group.startsAt)),
          _Detail(
            label: 'Duração',
            value: '${group.durationMinutes} min · ${group.difficulty.labelPt}',
          ),
          _Detail(label: 'Sua parte', value: formatPrice(group.priceCents)),
          const SizedBox(height: 8),
          Text(
            'O carimbo do Passaporte entra quando o pagamento está feito e a casa confirma o seu comparecimento.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: const Color(0xFF4A5B57),
              height: 1.35,
            ),
          ),
          if (pass.hasPhoto || pass.hasResult) ...[
            const SizedBox(height: 18),
            const Text(
              'Depois da sessão',
              style: TextStyle(
                color: checkinTeal,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (pass.hasPhoto) _GroupPhoto(pass: pass),
            if (pass.hasResult) ...[
              const SizedBox(height: 12),
              _Detail(
                label: 'Tempo',
                value: formatCheckinElapsed(pass.elapsedSeconds!),
                valueKey: AppKeys.checkinElapsed,
              ),
              _Detail(
                label: 'Resultado',
                value: pass.escaped! ? 'Escapou' : 'Não escapou',
                valueKey: AppKeys.checkinResult,
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: AppKeys.checkinDownload,
                onPressed: () => _download(context),
                icon: const Icon(Icons.download_outlined),
                label: const Text('Baixar lembrança'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: checkinTeal,
                  side: const BorderSide(color: checkinTeal),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Future<void> _download(BuildContext context) async {
    final lines = checkinSouvenirLines(
      playerName: seat.displayName,
      roomName: group.roomName,
      houseName: group.houseName,
      whenLabel: formatSession(group.startsAt),
      elapsedSeconds: pass.elapsedSeconds!,
      escaped: pass.escaped!,
    );
    final saved = await saveBytes(
      filename: 'escapematch-lembranca.pdf',
      bytes: checkinSouvenirPdf(lines),
      mime: 'application/pdf',
    );
    if (!context.mounted || saved) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Não consegui baixar a lembrança neste aparelho.'),
      ),
    );
  }
}

class _GroupPhoto extends StatelessWidget {
  const _GroupPhoto({required this.pass});

  final CheckinPass pass;

  @override
  Widget build(BuildContext context) {
    final bytes = pass.photoBytes;
    final url = pass.photoUrl;
    final ImageProvider? provider = bytes != null && bytes.isNotEmpty
        ? MemoryImage(bytes)
        : url != null && url.isNotEmpty
        ? NetworkImage(url)
        : null;
    if (provider == null) {
      return const SizedBox.shrink();
    }
    return Image(
      key: AppKeys.checkinPhoto,
      image: provider,
      height: 180,
      width: double.infinity,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) => const SizedBox.shrink(),
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (frame == null) {
          return const SizedBox(height: 180);
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 10),
            const Text(
              'Foto do grupo',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: child,
            ),
          ],
        );
      },
    );
  }
}

class _TicketShell extends StatelessWidget {
  const _TicketShell({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      key: AppKeys.checkinCard,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFE7E1D6)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
        child: child,
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.done});

  final String label;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final background = done ? checkinTeal : checkinAccent;
    final foreground = done ? Colors.white : checkinInk;
    return DecoratedBox(
      key: AppKeys.checkinStatus,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(
          label,
          style: TextStyle(color: foreground, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail({required this.label, required this.value, this.valueKey});

  final String label;
  final String value;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: const TextStyle(
                color: Color(0xFF4A5B57),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              key: valueKey,
              style: const TextStyle(
                color: checkinInk,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
