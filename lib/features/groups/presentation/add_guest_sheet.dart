import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/groups/data/guest_photo_picker.dart';
import 'package:scapematch/features/groups/domain/guest_photo.dart';
import 'package:scapematch/features/groups/domain/group_rules.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';

/// Nome e foto opcional antes de sentar o convidado.
class GuestDraft {
  const GuestDraft({required this.name, this.photo});

  final String name;
  final GuestPhoto? photo;
}

Future<GuestDraft?> showAddGuestSheet(BuildContext context) {
  return showModalBottomSheet<GuestDraft>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: const AddGuestSheet(),
    ),
  );
}

class AddGuestSheet extends ConsumerStatefulWidget {
  const AddGuestSheet({super.key});

  @override
  ConsumerState<AddGuestSheet> createState() => _AddGuestSheetState();
}

class _AddGuestSheetState extends ConsumerState<AddGuestSheet> {
  final _name = TextEditingController();
  GuestPhoto? _photo;
  String? _error;
  var _picking = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    setState(() {
      _picking = true;
      _error = null;
    });
    GuestPhoto? photo;
    try {
      photo = await ref.read(guestPhotoPickerProvider).pick();
    } on Object {
      photo = null;
      if (mounted) {
        setState(() => _error = GroupMessages.guestPhotoInvalid);
      }
    }
    if (!mounted) return;
    setState(() {
      _picking = false;
      if (photo != null) _photo = photo;
    });
  }

  void _submit() {
    final name = GroupRules.guestName(_name.text);
    if (name == null) {
      setState(() => _error = GroupMessages.guestNameInvalid);
      return;
    }
    Navigator.pop(context, GuestDraft(name: name, photo: _photo));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final photo = _photo;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              GroupMessages.addGuestTitle,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              GroupMessages.addGuestHelp,
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.35),
            ),
            const SizedBox(height: 16),
            TextField(
              key: AppKeys.guestName,
              controller: _name,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: GroupMessages.guestNameLabel,
                hintText: GroupMessages.guestNameHint,
              ),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _PhotoPreview(bytes: photo?.bytes),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    key: AppKeys.guestPhoto,
                    onPressed: _picking ? null : _pick,
                    child: Text(
                      photo == null
                          ? GroupMessages.guestPhoto
                          : GroupMessages.guestPhotoChange,
                    ),
                  ),
                ),
              ],
            ),
            if (photo != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => setState(() => _photo = null),
                  child: const Text(GroupMessages.guestPhotoRemove),
                ),
              ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.error,
                ),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              key: AppKeys.guestSubmit,
              onPressed: _submit,
              child: const Text(GroupMessages.guestSubmit),
            ),
          ],
        ),
      ),
    );
  }
}

class _PhotoPreview extends StatelessWidget {
  const _PhotoPreview({required this.bytes});

  final Uint8List? bytes;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final data = bytes;
    return CircleAvatar(
      key: AppKeys.guestFace('draft'),
      radius: 28,
      backgroundColor: scheme.primaryContainer,
      foregroundColor: scheme.onPrimaryContainer,
      backgroundImage: data == null ? null : MemoryImage(data),
      child: data == null ? const Icon(Icons.person_outline) : null,
    );
  }
}
