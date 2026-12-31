import 'package:flutter/material.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/groups/domain/entry_filters.dart';

/// Campos opcionais de quem pode entrar. Vazio deixa o grupo aberto.
class EntryFiltersFields extends StatelessWidget {
  const EntryFiltersFields({
    super.key,
    required this.rules,
    required this.onChanged,
  });

  final GroupEntryRules rules;
  final ValueChanged<GroupEntryRules> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ExpansionTile(
      key: AppKeys.entryFilters,
      tilePadding: EdgeInsets.zero,
      childrenPadding: EdgeInsets.zero,
      title: Text(
        'Quem pode entrar',
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w800,
        ),
      ),
      subtitle: Text(
        rules.isOpen
            ? 'Aberto a qualquer pessoa a partir de 13 anos'
            : rules.summary,
      ),
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 4),
            Text(
              'Opcional. Sem filtro, qualquer pessoa a partir de 13 anos pode entrar. A idade sai da data de nascimento e não aparece para o grupo.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _AgeField(
                    fieldKey: AppKeys.entryMinAge,
                    label: 'Idade mínima',
                    value: rules.minAge,
                    onChanged: (value) =>
                        onChanged(rules.copyWith(minAge: value)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _AgeField(
                    fieldKey: AppKeys.entryMaxAge,
                    label: 'Idade máxima',
                    value: rules.maxAge,
                    onChanged: (value) =>
                        onChanged(rules.copyWith(maxAge: value)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _ChoiceWrap(
              title: 'Gênero',
              choices: groupGenderChoices,
              selected: rules.genders,
              onChanged: (values) => onChanged(rules.copyWith(genders: values)),
            ),
            _ChoiceWrap(
              title: 'Experiência com escape room',
              choices: experienceChoices,
              selected: rules.experiences,
              onChanged: (values) =>
                  onChanged(rules.copyWith(experiences: values)),
            ),
            _ChoiceWrap(
              title: 'Idioma',
              choices: languageChoices,
              selected: rules.languages,
              onChanged: (values) =>
                  onChanged(rules.copyWith(languages: values)),
            ),
            _ChoiceWrap(
              title: 'Preferência de jogo',
              choices: playStyleChoices,
              selected: rules.playStyles,
              onChanged: (values) =>
                  onChanged(rules.copyWith(playStyles: values)),
            ),
          ],
        ),
      ],
    );
  }
}

class _AgeField extends StatelessWidget {
  const _AgeField({
    required this.fieldKey,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final Key fieldKey;
  final String label;
  final int? value;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      key: fieldKey,
      initialValue: value?.toString() ?? '',
      keyboardType: TextInputType.number,
      decoration: InputDecoration(labelText: label, hintText: 'Sem limite'),
      onChanged: (text) {
        final trimmed = text.trim();
        if (trimmed.isEmpty) {
          onChanged(null);
          return;
        }
        onChanged(int.tryParse(trimmed));
      },
    );
  }
}

class _ChoiceWrap extends StatelessWidget {
  const _ChoiceWrap({
    required this.title,
    required this.choices,
    required this.selected,
    required this.onChanged,
  });

  final String title;
  final List<(String, String)> choices;
  final List<String> selected;
  final ValueChanged<List<String>> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final choice in choices)
                FilterChip(
                  label: Text(choice.$2),
                  selected: selected.contains(choice.$1),
                  onSelected: (on) {
                    final next = [...selected];
                    if (on) {
                      if (!next.contains(choice.$1)) next.add(choice.$1);
                    } else {
                      next.remove(choice.$1);
                    }
                    onChanged(next);
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}
