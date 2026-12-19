import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/imaging/room_framer.dart';
import 'package:scapematch/core/observability/sentry_report.dart';
import 'package:scapematch/core/ui/window_class.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/features/catalog/domain/room_accent.dart';
import 'package:scapematch/features/catalog/domain/room_category.dart';
import 'package:scapematch/features/catalog/domain/room_frame.dart';
import 'package:scapematch/features/catalog/domain/room_picture.dart';
import 'package:scapematch/features/catalog/presentation/room_labels.dart';
import 'package:scapematch_parceiro/features/partner/data/photo_picker.dart';
import 'package:scapematch_parceiro/features/partner/data/room_photo_sync.dart';
import 'package:scapematch_parceiro/features/partner/data/scene_expansion.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_snapshot.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_palette.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_money.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_room_photos.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_session.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

typedef RoomSaveFailureReport = Future<void> Function(
  Object error,
  StackTrace stackTrace,
);

final roomSaveFailureReportProvider = Provider<RoomSaveFailureReport>(
  (ref) => reportarErroTratado,
);

/// Abre o formulário de sala. Devolve verdadeiro quando a sala foi gravada.
Future<bool?> showPartnerRoomForm(
  BuildContext context, {
  required PartnerSnapshot snapshot,
  EscapeRoom? room,
}) {
  final wide = isScapeDesktop(context);
  final height = MediaQuery.sizeOf(context).height;
  if (wide) {
    return showDialog<bool>(
      context: context,
      builder: (context) {
        return Dialog(
          child: SizedBox(
            width: 480,
            height: height > 760 ? 640 : height * 0.86,
            child: PartnerRoomForm(snapshot: snapshot, room: room),
          ),
        );
      },
    );
  }
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) {
      final inset = MediaQuery.viewInsetsOf(context).bottom;
      return Padding(
        padding: EdgeInsets.only(bottom: inset),
        child: SizedBox(
          height: height * 0.92,
          child: PartnerRoomForm(snapshot: snapshot, room: room),
        ),
      );
    },
  );
}

class PartnerRoomForm extends ConsumerStatefulWidget {
  const PartnerRoomForm({super.key, required this.snapshot, this.room});

  final PartnerSnapshot snapshot;
  final EscapeRoom? room;

  @override
  ConsumerState<PartnerRoomForm> createState() => _PartnerRoomFormState();
}

class _PartnerRoomFormState extends ConsumerState<PartnerRoomForm> {
  late final TextEditingController _name;
  late final TextEditingController _story;
  late final TextEditingController _duration;
  late final TextEditingController _minimum;
  late final TextEditingController _maximum;
  late final TextEditingController _price;
  late Difficulty _difficulty;
  late RoomCategory _category;
  late int _accent;
  String? _roomId;
  final List<RoomPhotoDraft> _photos = [];
  int? _selectedPhoto;
  var _frame = RoomFrame.card;
  String? _error;
  var _busy = false;
  var _expanding = false;
  var _preparingPhotos = false;

  /// Verdadeiro enquanto as fotos já salvas estão sendo lidas.
  var _loadingSavedPhotos = false;

  /// Verdadeiro quando o formulário conhece as fotos salvas. Só então salvar
  /// pode tirar foto. Sala nova começa verdadeiro.
  var _photosReady = false;

  Uint8List? _verticalBytes;
  var _verticalAsset = '';
  var _verticalDirty = false;
  var _verticalCleared = false;
  var _loadingVerticalArt = false;
  var _verticalReady = false;
  var _preparingVertical = false;

  @override
  void initState() {
    super.initState();
    final room = widget.room;
    _name = TextEditingController(text: room?.name ?? '');
    _story = TextEditingController(text: room?.theme ?? '');
    _category = room?.category ?? RoomCategory.mystery;
    _duration = TextEditingController(text: '${room?.durationMinutes ?? 60}');
    _minimum = TextEditingController(text: '${room?.minimumPlayers ?? 2}');
    _maximum = TextEditingController(text: '${room?.capacity ?? 6}');
    _price = TextEditingController(text: reaisField(room?.priceCents ?? 10900));
    _difficulty = room?.difficulty ?? Difficulty.medium;
    final index = room == null
        ? widget.snapshot.rooms.length
        : widget.snapshot.rooms.indexWhere((item) => item.id == room.id);
    final paletteIndex = index < 0 ? widget.snapshot.rooms.length : index;
    _roomId = room?.id;
    _accent = room == null || room.accent == 0
        ? agendaPalette[paletteIndex % agendaPalette.length]
        : roomAccentFromColumn(room.accent);
    _loadingSavedPhotos = room != null;
    _loadingVerticalArt = room != null;
    _verticalReady = room == null;
    _loadPictures();
    _loadVerticalArt();
  }

  Future<void> _loadVerticalArt() async {
    final room = widget.room;
    final roomId = _roomId;
    if (room == null || roomId == null) {
      _verticalReady = true;
      return;
    }
    final path = room.verticalImagePath;
    if (path.startsWith('assets/')) {
      try {
        final data = await rootBundle.load(path);
        if (!mounted) return;
        setState(() {
          _verticalAsset = path;
          _verticalBytes = data.buffer.asUint8List();
          _loadingVerticalArt = false;
          _verticalReady = true;
        });
      } on Object {
        try {
          final data = await rootBundle.load('packages/scapematch/$path');
          if (!mounted) return;
          setState(() {
            _verticalAsset = path;
            _verticalBytes = data.buffer.asUint8List();
            _loadingVerticalArt = false;
            _verticalReady = true;
          });
        } on Object {
          if (mounted) {
            setState(() {
              _verticalAsset = path;
              _loadingVerticalArt = false;
              _verticalReady = true;
            });
          }
        }
      }
      return;
    }
    try {
      final bytes = await ref
          .read(partnerRepositoryProvider)
          .loadVerticalArt(
            houseId: widget.snapshot.house.id,
            roomId: roomId,
          );
      if (!mounted) return;
      setState(() {
        _verticalBytes = bytes;
        _loadingVerticalArt = false;
        _verticalReady = true;
      });
    } on Object {
      if (mounted) {
        setState(() {
          _loadingVerticalArt = false;
          _verticalReady = false;
        });
      }
    }
  }

  Future<void> _pickVerticalArt() async {
    if (_preparingVertical || _busy || _loadingVerticalArt) return;
    setState(() => _preparingVertical = true);
    await Future<void>.delayed(Duration.zero);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    try {
      final picked = await ref.read(photoPickerProvider).pick();
      if (!mounted) return;
      if (picked.error != null) {
        setState(() => _error = picked.error);
      }
      if (picked.photos.isEmpty) return;
      setState(() {
        _verticalBytes = picked.photos.first;
        _verticalAsset = '';
        _verticalDirty = true;
        _verticalCleared = false;
      });
    } finally {
      if (mounted) setState(() => _preparingVertical = false);
    }
  }

  void _clearVerticalArt() {
    setState(() {
      _verticalBytes = null;
      _verticalAsset = '';
      _verticalDirty = false;
      _verticalCleared = true;
    });
  }

  Future<void> _loadPictures() async {
    final roomId = _roomId;
    if (roomId == null) {
      // Sala nova: não há foto salva. A lista do formulário é a verdade.
      _photosReady = true;
      return;
    }
    final List<RoomPicture> pictures;
    try {
      pictures = await ref
          .read(partnerRepositoryProvider)
          .loadRoomPhotos(houseId: widget.snapshot.house.id, roomId: roomId);
    } on Object {
      // Sem saber quais fotos estão salvas, salvar não mexe nelas.
      if (mounted) setState(() => _loadingSavedPhotos = false);
      return;
    }
    var unreadable = false;
    final loaded = <RoomPhotoDraft>[];
    for (final picture in pictures) {
      try {
        final image = await decodePhoto(picture.source);
        loaded.add(
          RoomPhotoDraft(
            id: picture.id,
            source: picture.source,
            image: image,
            storedPath: picture.storagePath,
            storedRowId: picture.storageRowId,
            ready: picture.frames.isEmpty ? null : picture.frames,
          ),
        );
      } on Object {
        // Foto salva que não abre não pode sumir do formulário: se sumisse,
        // salvar a apagaria.
        unreadable = true;
      }
    }
    if (!mounted) {
      for (final draft in loaded) {
        draft.dispose();
      }
      return;
    }
    setState(() {
      _loadingSavedPhotos = false;
      _photosReady = !unreadable;
      // Fotos que a casa enviou antes de terminar a leitura ficam depois.
      _photos.insertAll(0, loaded);
      if (_photos.isNotEmpty) _selectedPhoto ??= 0;
    });
  }

  /// Depois de um salvar que falhou, confere no banco quais fotos do
  /// formulário já estão gravadas e marca os rascunhos com a linha e o
  /// caminho. Mantém a ordem e as fotos que a casa escolheu no formulário.
  /// Se não conseguir ler, o próximo salvar não mexe nas fotos.
  Future<void> _refreshStoredPhotos() async {
    final roomId = _roomId;
    if (roomId == null) return;
    final List<RoomPicture> saved;
    try {
      saved = await ref
          .read(partnerRepositoryProvider)
          .loadRoomPhotos(houseId: widget.snapshot.house.id, roomId: roomId);
    } on Object {
      if (mounted) setState(() => _photosReady = false);
      return;
    }
    if (!mounted) return;
    final houseId = widget.snapshot.house.id;
    final unmatched = [...saved];
    setState(() {
      for (final draft in _photos) {
        final index = unmatched.indexWhere(
          (picture) => _sameStoredPhoto(draft, picture, houseId, roomId),
        );
        if (index < 0) continue;
        final picture = unmatched.removeAt(index);
        draft.storedPath = picture.storagePath;
        draft.storedRowId = picture.storageRowId;
      }
      _photosReady = true;
    });
  }

  bool _sameStoredPhoto(
    RoomPhotoDraft draft,
    RoomPicture picture,
    String houseId,
    String roomId,
  ) {
    if (draft.storedRowId != null) {
      return draft.storedRowId == picture.storageRowId;
    }
    final path = picture.storagePath;
    if (path == null) return false;
    if (draft.storedPath != null) return draft.storedPath == path;
    // Foto nova desta sessão: o arquivo leva o id do rascunho.
    return path == roomPhotoObjectPath(houseId, roomId, draft.id);
  }

  @override
  void dispose() {
    _name.dispose();
    _story.dispose();
    _duration.dispose();
    _minimum.dispose();
    _maximum.dispose();
    _price.dispose();
    for (final photo in _photos) {
      photo.dispose();
    }
    super.dispose();
  }

  Future<void> _addPhotos() async {
    if (_preparingPhotos || _busy) {
      return;
    }
    setState(() => _preparingPhotos = true);
    // No web o compute roda na thread da tela. O timer cede o evento e o
    // fim do quadro seguinte pinta o aviso antes da decodificação.
    await Future<void>.delayed(Duration.zero);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) {
      return;
    }
    try {
      final picked = await ref.read(photoPickerProvider).pick();
      if (!mounted) {
        return;
      }
      if (picked.error != null) {
        setState(() => _error = picked.error);
      }
      final files = picked.photos;
      if (files.isEmpty) {
        return;
      }
      for (var index = 0; index < files.length; index++) {
        try {
          final image = await decodePhoto(files[index]);
          _photos.add(
            RoomPhotoDraft(
              id: 'pic-${DateTime.now().microsecondsSinceEpoch}-$index',
              source: files[index],
              image: image,
            ),
          );
        } on Object {
          if (mounted) {
            setState(() => _error = PartnerMessages.roomPhotoUnread);
          }
        }
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _selectedPhoto ??= _photos.isEmpty ? null : 0;
      });
    } finally {
      if (mounted) {
        setState(() => _preparingPhotos = false);
      }
    }
  }

  Future<void> _expand() async {
    final index = _selectedPhoto;
    if (index == null) {
      return;
    }
    final draft = _photos[index];
    setState(() {
      _expanding = true;
      _error = null;
    });
    try {
      final provider = ref.read(sceneExpansionProvider);
      final bytes = await provider.expand(
        source: draft.image,
        frame: _frame,
      );
      final painted = await decodePhoto(bytes);
      if (!mounted) {
        painted.dispose();
        return;
      }
      setState(() {
        draft.rememberExpansion(
          _frame,
          bytes,
          painted,
          simulatedFill: provider.isSimulation,
        );
      });
    } on SceneExpansionException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
      }
    } on Object {
      if (mounted) {
        setState(() => _error = 'Não foi possível expandir o cenário.');
      }
    } finally {
      if (mounted) {
        setState(() => _expanding = false);
      }
    }
  }

  Future<void> _save() async {
    final price = parseReais(_price.text);
    if (price == null) {
      setState(() => _error = 'Informe o preço em reais.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    var leave = false;
    try {
      final pictures = [
        for (final photo in _photos) await photo.toPicture(),
      ];
      if (!mounted) {
        return;
      }
      final saved = await ref.read(partnerRepositoryProvider).saveRoom(
        houseId: widget.snapshot.house.id,
        roomId: _roomId,
        name: _name.text,
        theme: _story.text,
        category: _category,
        difficulty: _difficulty,
        durationMinutes: int.tryParse(_duration.text.trim()) ?? 0,
        minimumPlayers: int.tryParse(_minimum.text.trim()) ?? 0,
        capacity: int.tryParse(_maximum.text.trim()) ?? 0,
        priceCents: price,
        accent: _accent,
        pictures: pictures,
        syncPhotos: _photosReady,
        verticalArtBytes: _verticalDirty ? _verticalBytes : null,
        clearVerticalArt: _verticalCleared,
        syncVerticalArt: _verticalReady,
      );
      if (saved.roomId != null) {
        _roomId = saved.roomId;
      }
      if (!mounted) {
        return;
      }
      if (saved.error != null) {
        _error = saved.error;
        // A sala foi gravada, mas as fotos podem ter parado no meio: parte
        // já está no banco. Relê para os rascunhos ganharem a linha e o
        // caminho gravados; senão o próximo salvar inseriria de novo.
        await _refreshStoredPhotos();
        return;
      }
      ref.read(partnerRevisionProvider.notifier).bump();
      leave = true;
      Navigator.pop(context, true);
    } on Object catch (error, stackTrace) {
      leave = false;
      try {
        await ref.read(roomSaveFailureReportProvider)(error, stackTrace);
      } on Object {
        // O aviso na tela não depende do Sentry.
      }
      _error = PartnerMessages.saveRoomFailed;
      await _refreshStoredPhotos();
    } finally {
      if (mounted && !leave) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final creating = widget.room == null;
    return SingleChildScrollView(
      key: PartnerKeys.roomForm,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
        Text(
          creating ? PartnerMessages.newRoom : PartnerMessages.editRoom,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          key: PartnerKeys.agendaRoomName,
          controller: _name,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: PartnerMessages.roomName,
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: PartnerKeys.roomStory,
          controller: _story,
          minLines: 2,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: PartnerMessages.roomStory,
            hintText: PartnerMessages.roomStoryHint,
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          PartnerMessages.roomCategory,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final category in RoomCategory.values)
              ChoiceChip(
                key: PartnerKeys.roomCategory(category.name),
                label: Text(roomCategoryLabel(category)),
                selected: _category == category,
                onSelected: (_) => setState(() => _category = category),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          'Dificuldade',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final level in Difficulty.values)
              ChoiceChip(
                label: Text(level.labelPt),
                selected: _difficulty == level,
                onSelected: (_) => setState(() => _difficulty = level),
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _duration,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: PartnerMessages.roomDuration,
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          PartnerMessages.roomPlayers,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _minimum,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: PartnerMessages.roomMinimum,
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _maximum,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: PartnerMessages.roomMaximum,
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _price,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: PartnerMessages.priceLabel,
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          PartnerMessages.roomColor,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final value in agendaPalette)
              Tooltip(
                message: PartnerMessages.roomColor,
                child: InkWell(
                  onTap: () => setState(() => _accent = value),
                  customBorder: const CircleBorder(),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: Color(value),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _accent == value
                            ? Theme.of(context).colorScheme.onSurface
                            : Colors.transparent,
                        width: 3,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 20),
        RoomPhotoStudio(
          photos: _photos,
          selected: _selectedPhoto,
          frame: _frame,
          expanding: _expanding,
          preparing: _preparingPhotos || _loadingSavedPhotos,
          error: null,
          onAdd: _addPhotos,
          onSelect: (index) => setState(() => _selectedPhoto = index),
          onFrame: (frame) => setState(() => _frame = frame),
          onExpand: _expand,
          onRemove: (index) {
            setState(() {
              _photos.removeAt(index).dispose();
              if (_photos.isEmpty) {
                _selectedPhoto = null;
              } else if (_selectedPhoto != null && _selectedPhoto! >= _photos.length) {
                _selectedPhoto = _photos.length - 1;
              }
            });
          },
          onMove: (index, delta) {
            setState(() {
              final next = index + delta;
              final photo = _photos.removeAt(index);
              _photos.insert(next, photo);
              _selectedPhoto = next;
            });
          },
          onCover: (index) {
            setState(() {
              final photo = _photos.removeAt(index);
              _photos.insert(0, photo);
              _selectedPhoto = 0;
            });
          },
          onPlace: (frame, placement) {
            final index = _selectedPhoto;
            if (index == null) {
              return;
            }
            setState(() => _photos[index].place(frame, placement));
          },
        ),
        const SizedBox(height: 20),
        _VerticalArtStudio(
          bytes: _verticalBytes,
          asset: _verticalAsset,
          preparing: _preparingVertical || _loadingVerticalArt,
          onAdd: _pickVerticalArt,
          onRemove: (_verticalBytes != null || _verticalAsset.isNotEmpty)
              ? _clearVerticalArt
              : null,
        ),
        if (!_loadingVerticalArt && !_verticalReady) ...[
          const SizedBox(height: 12),
          Text(
            PartnerMessages.roomVerticalArtNotLoaded,
            key: PartnerKeys.roomVerticalNotLoaded,
          ),
        ],
        if (!_loadingSavedPhotos && !_photosReady) ...[
          const SizedBox(height: 12),
          Text(
            PartnerMessages.roomPhotosNotLoaded,
            key: PartnerKeys.roomPhotosNotLoaded,
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          key: PartnerKeys.agendaSaveRoom,
          onPressed:
              _busy ||
                  _preparingPhotos ||
                  _loadingSavedPhotos ||
                  _preparingVertical ||
                  _loadingVerticalArt
              ? null
              : _save,
          child: const Text(PartnerMessages.saveRoom),
        ),
        ],
      ),
    );
  }
}

/// Prévia da arte vertical na faixa 112×317 do card da Home.
class _VerticalArtStudio extends StatelessWidget {
  const _VerticalArtStudio({
    required this.bytes,
    required this.asset,
    required this.preparing,
    required this.onAdd,
    required this.onRemove,
  });

  final Uint8List? bytes;
  final String asset;
  final bool preparing;
  final VoidCallback onAdd;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasArt = bytes != null || asset.isNotEmpty;
    return Column(
      key: PartnerKeys.roomVerticalArt,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          PartnerMessages.roomVerticalArt,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          PartnerMessages.roomVerticalArtBody,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          key: PartnerKeys.roomVerticalPreview,
          width: 112,
          height: 317,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: ColoredBox(
              color: scheme.surfaceContainerHighest,
              child: preparing
                  ? const Center(child: CircularProgressIndicator())
                  : bytes != null
                  ? Image.memory(bytes!, fit: BoxFit.cover)
                  : asset.startsWith('assets/')
                  ? Image.asset(
                      asset,
                      package: 'scapematch',
                      fit: BoxFit.cover,
                    )
                  : Center(
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          PartnerMessages.roomVerticalArtEmpty,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(
              key: PartnerKeys.roomVerticalAdd,
              onPressed: preparing ? null : onAdd,
              child: Text(
                hasArt
                    ? PartnerMessages.roomVerticalArtReplace
                    : PartnerMessages.roomVerticalArtAdd,
              ),
            ),
            if (onRemove != null)
              TextButton(
                key: PartnerKeys.roomVerticalRemove,
                onPressed: preparing ? null : onRemove,
                child: const Text(PartnerMessages.roomVerticalArtRemove),
              ),
          ],
        ),
      ],
    );
  }
}
