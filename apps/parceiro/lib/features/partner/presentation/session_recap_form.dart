import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch_parceiro/features/partner/data/partner_repository.dart';
import 'package:scapematch_parceiro/features/partner/data/photo_picker.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_session.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

const _teal = Color(0xFF0F4C4A);
const _ink = Color(0xFF161513);

class SessionRecapPanel extends ConsumerStatefulWidget {
  const SessionRecapPanel({
    super.key,
    required this.houseId,
    required this.groupId,
    required this.durationMinutes,
  });

  final String houseId;
  final String groupId;
  final int durationMinutes;

  @override
  ConsumerState<SessionRecapPanel> createState() => _SessionRecapPanelState();
}

class _SessionRecapPanelState extends ConsumerState<SessionRecapPanel> {
  SessionRecapDraft? _draft;
  var _ready = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final draft = await ref
        .read(partnerRepositoryProvider)
        .loadSessionRecap(houseId: widget.houseId, groupId: widget.groupId);
    if (!mounted) {
      return;
    }
    setState(() {
      _draft = draft;
      _ready = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final draft = _draft;
    final minutes = draft?.elapsedSeconds == null
        ? ''
        : '${draft!.elapsedSeconds! ~/ 60}';
    final seconds = draft?.elapsedSeconds == null
        ? ''
        : '${draft!.elapsedSeconds! % 60}';
    return SessionRecapForm(
      durationMinutes: widget.durationMinutes,
      initialMinutes: minutes,
      initialSeconds: seconds,
      initialEscaped: draft?.escaped,
      hasPhoto: draft?.hasPhoto ?? false,
      onPickPhoto: () async {
        final picked = await ref.read(photoPickerProvider).pick();
        if (picked.error != null) {
          throw StateError(picked.error!);
        }
        if (picked.photos.isEmpty) {
          return null;
        }
        return picked.photos.first;
      },
      onSave:
          ({
            required int elapsedSeconds,
            required bool escaped,
            Uint8List? photo,
          }) {
            return ref
                .read(partnerRepositoryProvider)
                .recordSessionRecap(
                  houseId: widget.houseId,
                  groupId: widget.groupId,
                  elapsedSeconds: elapsedSeconds,
                  escaped: escaped,
                  photoJpeg: photo,
                );
          },
      onClearPhoto: () {
        return ref
            .read(partnerRepositoryProvider)
            .clearSessionPhoto(
              houseId: widget.houseId,
              groupId: widget.groupId,
            );
      },
      onSaved: () => ref.read(partnerRevisionProvider.notifier).bump(),
    );
  }
}

class SessionRecapForm extends StatefulWidget {
  const SessionRecapForm({
    super.key,
    required this.durationMinutes,
    required this.onSave,
    required this.onPickPhoto,
    this.initialMinutes = '',
    this.initialSeconds = '',
    this.initialEscaped,
    this.hasPhoto = false,
    this.onClearPhoto,
    this.onSaved,
  });

  final int durationMinutes;
  final String initialMinutes;
  final String initialSeconds;
  final bool? initialEscaped;
  final bool hasPhoto;
  final Future<String?> Function()? onClearPhoto;
  final Future<Uint8List?> Function() onPickPhoto;
  final Future<String?> Function({
    required int elapsedSeconds,
    required bool escaped,
    Uint8List? photo,
  })
  onSave;
  final VoidCallback? onSaved;

  @override
  State<SessionRecapForm> createState() => _SessionRecapFormState();
}

class _SessionRecapFormState extends State<SessionRecapForm> {
  late final TextEditingController _minutes;
  late final TextEditingController _seconds;
  bool? _escaped;
  Uint8List? _photo;
  var _photoCleared = false;
  String? _error;
  var _busy = false;
  var _saved = false;

  @override
  void initState() {
    super.initState();
    _minutes = TextEditingController(text: widget.initialMinutes);
    _seconds = TextEditingController(text: widget.initialSeconds);
    _escaped = widget.initialEscaped;
  }

  @override
  void dispose() {
    _minutes.dispose();
    _seconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          PartnerMessages.recapTitle,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            color: _ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          PartnerMessages.recapBody,
          style: theme.textTheme.bodyMedium?.copyWith(height: 1.35),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: PartnerKeys.recapMinutes,
                controller: _minutes,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Minutos'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                key: PartnerKeys.recapSeconds,
                controller: _seconds,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Segundos'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              key: PartnerKeys.recapEscaped,
              label: const Text('Escapou'),
              selected: _escaped == true,
              onSelected: (_) => setState(() => _escaped = true),
            ),
            ChoiceChip(
              key: PartnerKeys.recapMissed,
              label: const Text('Não escapou'),
              selected: _escaped == false,
              onSelected: (_) => setState(() => _escaped = false),
            ),
          ],
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: PartnerKeys.recapPhoto,
          onPressed: _busy ? null : _pick,
          icon: const Icon(Icons.photo_camera_outlined),
          label: Text(
            _photo != null || (widget.hasPhoto && !_photoCleared)
                ? 'Trocar foto do grupo'
                : 'Foto do grupo',
          ),
        ),
        if (widget.hasPhoto && !_photoCleared && widget.onClearPhoto != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: PartnerKeys.recapClearPhoto,
              onPressed: _busy ? null : _clearPhoto,
              child: const Text('Remover foto'),
            ),
          ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(
            _error!,
            key: PartnerKeys.recapError,
            style: TextStyle(
              color: Theme.of(context).colorScheme.error,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
        if (_saved) ...[
          const SizedBox(height: 8),
          const Text(
            'Resultado na reserva dos jogadores.',
            key: Key('session-recap-saved'),
            style: TextStyle(color: _teal, fontWeight: FontWeight.w800),
          ),
        ],
        const SizedBox(height: 8),
        FilledButton(
          key: PartnerKeys.recapSave,
          onPressed: _busy ? null : _save,
          child: Text(_busy ? 'Salvando...' : 'Salvar resultado'),
        ),
      ],
    );
  }

  Future<void> _clearPhoto() async {
    final clear = widget.onClearPhoto;
    if (clear == null) {
      return;
    }
    setState(() => _busy = true);
    final error = await clear();
    if (!mounted) {
      return;
    }
    setState(() {
      _busy = false;
      _error = error;
      if (error == null) {
        _photoCleared = true;
        _photo = null;
      }
    });
  }

  Future<void> _pick() async {
    try {
      final bytes = await widget.onPickPhoto();
      if (!mounted || bytes == null) {
        return;
      }
      setState(() {
        _photo = bytes;
        _error = null;
      });
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _error = '$error'.replaceFirst('Bad state: ', ''));
    }
  }

  Future<void> _save() async {
    final minutes = int.tryParse(_minutes.text.trim()) ?? 0;
    final seconds = int.tryParse(_seconds.text.trim()) ?? 0;
    if (seconds > 59) {
      setState(() => _error = 'Os segundos ficam entre 0 e 59.');
      return;
    }
    final total = (minutes * 60) + seconds;
    final limit = widget.durationMinutes * 60;
    if (total < 1 || total > limit) {
      setState(() {
        _error = 'O tempo fica entre 1 segundo e a duração da sala.';
      });
      return;
    }
    final escaped = _escaped;
    if (escaped == null) {
      setState(() => _error = 'Marque se o grupo escapou.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.onSave(
      elapsedSeconds: total,
      escaped: escaped,
      photo: _photo,
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _busy = false;
      _error = error;
      _saved = error == null;
    });
    if (error == null) {
      widget.onSaved?.call();
    }
  }
}
