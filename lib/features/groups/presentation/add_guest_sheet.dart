import 'package:flutter/material.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/groups/domain/group_rules.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';

/// Nome antes de sentar o convidado.
class GuestDraft {
  const GuestDraft({required this.name});

  final String name;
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

class AddGuestSheet extends StatefulWidget {
  const AddGuestSheet({super.key});

  @override
  State<AddGuestSheet> createState() => _AddGuestSheetState();
}

class _AddGuestSheetState extends State<AddGuestSheet> {
  final _name = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final name = GroupRules.guestName(_name.text);
    if (name == null) {
      setState(() => _error = GroupMessages.guestNameInvalid);
      return;
    }
    Navigator.pop(context, GuestDraft(name: name));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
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
