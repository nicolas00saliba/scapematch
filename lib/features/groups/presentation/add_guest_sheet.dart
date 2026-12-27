import 'package:flutter/material.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/groups/domain/entry_filters.dart';
import 'package:scapematch/features/groups/domain/group_rules.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';

/// Nome antes de sentar o convidado.
class GuestDraft {
  const GuestDraft({
    required this.name,
    this.age,
    this.gender,
    this.experience,
    this.language,
    this.playStyle,
  });

  final String name;
  final int? age;
  final String? gender;
  final String? experience;
  final String? language;
  final String? playStyle;
}

Future<GuestDraft?> showAddGuestSheet(
  BuildContext context, {
  GroupEntryRules rules = GroupEntryRules.open,
}) {
  return showModalBottomSheet<GuestDraft>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: AddGuestSheet(rules: rules),
    ),
  );
}

class AddGuestSheet extends StatefulWidget {
  const AddGuestSheet({super.key, this.rules = GroupEntryRules.open});

  final GroupEntryRules rules;

  @override
  State<AddGuestSheet> createState() => _AddGuestSheetState();
}

class _AddGuestSheetState extends State<AddGuestSheet> {
  final _name = TextEditingController();
  final _age = TextEditingController();
  String? _gender;
  String? _experience;
  String? _language;
  String? _playStyle;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _age.dispose();
    super.dispose();
  }

  void _submit() {
    final name = GroupRules.guestName(_name.text);
    if (name == null) {
      setState(() => _error = GroupMessages.guestNameInvalid);
      return;
    }
    final rules = widget.rules;
    final age = int.tryParse(_age.text.trim());
    if (!rules.isOpen) {
      final block = entryBlockReason(
        rules: rules,
        profile: PlayProfile(
          birthDate: age == null
              ? null
              : DateTime(DateTime.now().year - age, 1, 1),
          gender: _gender,
          experience: _experience,
          language: _language,
          playStyle: _playStyle,
        ),
        now: DateTime.now(),
      );
      if (block != null) {
        setState(() => _error = entryBlockMessage(block));
        return;
      }
    }
    Navigator.pop(
      context,
      GuestDraft(
        name: name,
        age: age,
        gender: _gender,
        experience: _experience,
        language: _language,
        playStyle: _playStyle,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: SingleChildScrollView(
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
              if (!widget.rules.isOpen) ...[
                const SizedBox(height: 12),
                const Text(
                  'Este grupo tem filtro. Informe só o que ele pede. O dado do convidado não fica gravado.',
                ),
                if (widget.rules.minAge != null ||
                    widget.rules.maxAge != null) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: _age,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Idade do convidado',
                    ),
                  ),
                ],
                if (widget.rules.genders.isNotEmpty)
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _gender,
                    decoration: const InputDecoration(labelText: 'Gênero'),
                    items: [
                      for (final choice in genderChoices)
                        DropdownMenuItem(
                          value: choice.$1,
                          child: Text(choice.$2),
                        ),
                    ],
                    onChanged: (value) => setState(() => _gender = value),
                  ),
                if (widget.rules.experiences.isNotEmpty)
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _experience,
                    decoration: const InputDecoration(labelText: 'Experiência'),
                    items: [
                      for (final choice in experienceChoices)
                        DropdownMenuItem(
                          value: choice.$1,
                          child: Text(choice.$2),
                        ),
                    ],
                    onChanged: (value) => setState(() => _experience = value),
                  ),
                if (widget.rules.languages.isNotEmpty)
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _language,
                    decoration: const InputDecoration(labelText: 'Idioma'),
                    items: [
                      for (final choice in languageChoices)
                        DropdownMenuItem(
                          value: choice.$1,
                          child: Text(choice.$2),
                        ),
                    ],
                    onChanged: (value) => setState(() => _language = value),
                  ),
                if (widget.rules.playStyles.isNotEmpty)
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _playStyle,
                    decoration: const InputDecoration(labelText: 'Preferência'),
                    items: [
                      for (final choice in playStyleChoices)
                        DropdownMenuItem(
                          value: choice.$1,
                          child: Text(choice.$2),
                        ),
                    ],
                    onChanged: (value) => setState(() => _playStyle = value),
                  ),
              ],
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
      ),
    );
  }
}
