import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/auth/presentation/auth_controller.dart';
import 'package:scapematch/features/groups/domain/entry_filters.dart';
import 'package:scapematch/providers/repositories.dart';

/// Campos opcionais. Não aparecem para outras pessoas.
class PlayProfileFields extends ConsumerStatefulWidget {
  const PlayProfileFields({super.key});

  @override
  ConsumerState<PlayProfileFields> createState() => _PlayProfileFieldsState();
}

class _PlayProfileFieldsState extends ConsumerState<PlayProfileFields> {
  PlayProfile _profile = const PlayProfile();
  var _loaded = false;
  var _saving = false;
  String? _notice;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final user = ref.read(authSessionProvider);
    if (user == null) return;
    final profile = await ref
        .read(playProfileStoreProvider)
        .load(user.id, birthDate: user.birthDate);
    if (!mounted) return;
    setState(() {
      _profile = profile;
      _loaded = true;
    });
  }

  Future<void> _save() async {
    final user = ref.read(authSessionProvider);
    if (user == null) return;
    setState(() {
      _saving = true;
      _notice = null;
    });
    try {
      await ref.read(playProfileStoreProvider).save(user.id, _profile);
      if (!mounted) return;
      setState(
        () => _notice = 'Preferências salvas. Elas não aparecem no grupo.',
      );
    } on Object {
      if (!mounted) return;
      setState(() => _notice = 'Não foi possível salvar. Tente de novo.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 20),
        Text(
          'Para filtros de grupo',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Opcional. Serve só quando um grupo pede gênero, experiência, idioma ou preferência. Ninguém mais vê estes dados. A idade continua saindo da data de nascimento, que também não aparece no grupo.',
          style: theme.textTheme.bodyMedium?.copyWith(height: 1.35),
        ),
        const SizedBox(height: 8),
        _dropdown(
          label: 'Gênero',
          value: _profile.gender,
          choices: genderChoices,
          onChanged: (value) =>
              setState(() => _profile = _profile.copyWith(gender: value)),
        ),
        _dropdown(
          label: 'Experiência com escape room',
          value: _profile.experience,
          choices: experienceChoices,
          onChanged: (value) =>
              setState(() => _profile = _profile.copyWith(experience: value)),
        ),
        _dropdown(
          label: 'Idioma',
          value: _profile.language,
          choices: languageChoices,
          onChanged: (value) =>
              setState(() => _profile = _profile.copyWith(language: value)),
        ),
        _dropdown(
          label: 'Preferência de jogo',
          value: _profile.playStyle,
          choices: playStyleChoices,
          onChanged: (value) =>
              setState(() => _profile = _profile.copyWith(playStyle: value)),
        ),
        const SizedBox(height: 8),
        FilledButton(
          key: AppKeys.playProfileSave,
          onPressed: _saving ? null : _save,
          child: const Text('Salvar preferências'),
        ),
        if (_notice != null) ...[const SizedBox(height: 8), Text(_notice!)],
      ],
    );
  }

  Widget _dropdown({
    required String label,
    required String? value,
    required List<(String, String)> choices,
    required ValueChanged<String?> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DropdownButtonFormField<String>(
        initialValue: value,
        decoration: InputDecoration(labelText: label),
        items: [
          const DropdownMenuItem(value: null, child: Text('Não informar')),
          for (final choice in choices)
            DropdownMenuItem(value: choice.$1, child: Text(choice.$2)),
        ],
        onChanged: onChanged,
      ),
    );
  }
}

/// Pede só o que o grupo exige e o perfil ainda não tem.
Future<bool> ensurePlayProfileForGroup(
  BuildContext context,
  WidgetRef ref,
  GroupEntryRules rules,
) async {
  if (rules.isOpen) return true;
  final user = ref.read(authSessionProvider);
  if (user == null) return true;
  final store = ref.read(playProfileStoreProvider);
  var profile = await store.load(user.id, birthDate: user.birthDate);
  final block = entryBlockReason(
    rules: rules,
    profile: profile,
    now: DateTime.now(),
  );
  if (block == null) return true;
  if (!context.mounted) return false;
  final message = entryBlockMessage(block);
  if (block.endsWith('_mismatch') ||
      block == 'menor de 13 anos' ||
      block == 'menor de 18 anos' ||
      block == 'responsavel_required') {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message ?? 'Este grupo não combina com o perfil.'),
      ),
    );
    return false;
  }
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _MissingProfileSheet(rules: rules, profile: profile),
  );
  return saved == true;
}

class _MissingProfileSheet extends ConsumerStatefulWidget {
  const _MissingProfileSheet({required this.rules, required this.profile});

  final GroupEntryRules rules;
  final PlayProfile profile;

  @override
  ConsumerState<_MissingProfileSheet> createState() =>
      _MissingProfileSheetState();
}

class _MissingProfileSheetState extends ConsumerState<_MissingProfileSheet> {
  late PlayProfile _profile = widget.profile;
  var _saving = false;
  String? _error;

  Future<void> _save() async {
    final user = ref.read(authSessionProvider);
    if (user == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(playProfileStoreProvider).save(user.id, _profile);
      if (!mounted) return;
      Navigator.pop(context, true);
    } on Object {
      if (!mounted) return;
      setState(() => _error = 'Não foi possível salvar. Tente de novo.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rules = widget.rules;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Complete o perfil para entrar',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            const Text(
              'Este grupo pediu um filtro. O que você informar fica só na sua conta e não aparece para as outras pessoas.',
            ),
            if (rules.genders.isNotEmpty)
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _profile.gender,
                decoration: const InputDecoration(labelText: 'Gênero'),
                items: [
                  for (final choice in genderChoices)
                    DropdownMenuItem(value: choice.$1, child: Text(choice.$2)),
                ],
                onChanged: (value) =>
                    setState(() => _profile = _profile.copyWith(gender: value)),
              ),
            if (rules.experiences.isNotEmpty)
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _profile.experience,
                decoration: const InputDecoration(labelText: 'Experiência'),
                items: [
                  for (final choice in experienceChoices)
                    DropdownMenuItem(value: choice.$1, child: Text(choice.$2)),
                ],
                onChanged: (value) => setState(
                  () => _profile = _profile.copyWith(experience: value),
                ),
              ),
            if (rules.languages.isNotEmpty)
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _profile.language,
                decoration: const InputDecoration(labelText: 'Idioma'),
                items: [
                  for (final choice in languageChoices)
                    DropdownMenuItem(value: choice.$1, child: Text(choice.$2)),
                ],
                onChanged: (value) => setState(
                  () => _profile = _profile.copyWith(language: value),
                ),
              ),
            if (rules.playStyles.isNotEmpty)
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _profile.playStyle,
                decoration: const InputDecoration(labelText: 'Preferência'),
                items: [
                  for (final choice in playStyleChoices)
                    DropdownMenuItem(value: choice.$1, child: Text(choice.$2)),
                ],
                onChanged: (value) => setState(
                  () => _profile = _profile.copyWith(playStyle: value),
                ),
              ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Salvar e continuar'),
            ),
          ],
        ),
      ),
    );
  }
}
