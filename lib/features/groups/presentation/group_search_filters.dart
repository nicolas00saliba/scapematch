import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/groups/domain/entry_filters.dart';
import 'package:scapematch/features/groups/domain/group.dart';

class GroupSearchFiltersController extends Notifier<GroupSearchFilters> {
  @override
  GroupSearchFilters build() => GroupSearchFilters.empty;

  void set(GroupSearchFilters filters) => state = filters;

  void clear() => state = GroupSearchFilters.empty;
}

final groupSearchFiltersProvider =
    NotifierProvider<GroupSearchFiltersController, GroupSearchFilters>(
      GroupSearchFiltersController.new,
    );

List<Group> filterGroupsByEntrySearch(
  List<Group> groups,
  GroupSearchFilters filters,
) {
  if (filters.isEmpty) return groups;
  return [
    for (final group in groups)
      if (filters.matches(group.entryRules)) group,
  ];
}

/// Filtros de quem procura grupo. Limpar volta a lista inteira.
class GroupSearchFilterBar extends ConsumerWidget {
  const GroupSearchFilterBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filters = ref.watch(groupSearchFiltersProvider);
    return Padding(
      key: AppKeys.groupSearchFilters,
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          FilterChip(
            label: Text(
              filters.age == null ? 'Idade' : '${filters.age} anos',
            ),
            selected: filters.age != null,
            onSelected: (_) => _pickAge(context, ref, filters),
          ),
          _chip(
            label: filters.gender == null
                ? 'Gênero'
                : genderLabel(filters.gender!),
            selected: filters.gender != null,
            onTap: () => _pickChoice(
              context,
              title: 'Gênero',
              choices: genderChoices.where((item) => item.$1 != 'prefer_not').toList(),
              current: filters.gender,
              onPicked: (value) => ref
                  .read(groupSearchFiltersProvider.notifier)
                  .set(
                    GroupSearchFilters(
                      age: filters.age,
                      gender: value,
                      experience: filters.experience,
                      language: filters.language,
                      playStyle: filters.playStyle,
                    ),
                  ),
            ),
          ),
          _chip(
            label: filters.experience == null
                ? 'Experiência'
                : experienceLabel(filters.experience!),
            selected: filters.experience != null,
            onTap: () => _pickChoice(
              context,
              title: 'Experiência',
              choices: experienceChoices,
              current: filters.experience,
              onPicked: (value) => ref
                  .read(groupSearchFiltersProvider.notifier)
                  .set(
                    GroupSearchFilters(
                      age: filters.age,
                      gender: filters.gender,
                      experience: value,
                      language: filters.language,
                      playStyle: filters.playStyle,
                    ),
                  ),
            ),
          ),
          _chip(
            label: filters.language == null
                ? 'Idioma'
                : languageLabel(filters.language!),
            selected: filters.language != null,
            onTap: () => _pickChoice(
              context,
              title: 'Idioma',
              choices: languageChoices,
              current: filters.language,
              onPicked: (value) => ref
                  .read(groupSearchFiltersProvider.notifier)
                  .set(
                    GroupSearchFilters(
                      age: filters.age,
                      gender: filters.gender,
                      experience: filters.experience,
                      language: value,
                      playStyle: filters.playStyle,
                    ),
                  ),
            ),
          ),
          _chip(
            label: filters.playStyle == null
                ? 'Preferência'
                : playStyleLabel(filters.playStyle!),
            selected: filters.playStyle != null,
            onTap: () => _pickChoice(
              context,
              title: 'Preferência de jogo',
              choices: playStyleChoices,
              current: filters.playStyle,
              onPicked: (value) => ref
                  .read(groupSearchFiltersProvider.notifier)
                  .set(
                    GroupSearchFilters(
                      age: filters.age,
                      gender: filters.gender,
                      experience: filters.experience,
                      language: filters.language,
                      playStyle: value,
                    ),
                  ),
            ),
          ),
          if (!filters.isEmpty)
            TextButton(
              key: AppKeys.clearGroupFilters,
              onPressed: () =>
                  ref.read(groupSearchFiltersProvider.notifier).clear(),
              child: const Text('Limpar filtros'),
            ),
        ],
      ),
    );
  }

  Widget _chip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }

  Future<void> _pickAge(
    BuildContext context,
    WidgetRef ref,
    GroupSearchFilters filters,
  ) async {
    final controller = TextEditingController(
      text: filters.age?.toString() ?? '',
    );
    final picked = await showDialog<int?>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Idade'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Idade para achar grupo',
            hintText: '18 a 99',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () {
              final age = int.tryParse(controller.text.trim());
              Navigator.pop(context, age);
            },
            child: const Text('Aplicar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (picked == null) return;
    ref
        .read(groupSearchFiltersProvider.notifier)
        .set(
          GroupSearchFilters(
            age: picked,
            gender: filters.gender,
            experience: filters.experience,
            language: filters.language,
            playStyle: filters.playStyle,
          ),
        );
  }

  Future<void> _pickChoice(
    BuildContext context, {
    required String title,
    required List<(String, String)> choices,
    required String? current,
    required ValueChanged<String?> onPicked,
  }) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: Text(title)),
            for (final choice in choices)
              ListTile(
                title: Text(choice.$2),
                selected: choice.$1 == current,
                onTap: () => Navigator.pop(context, choice.$1),
              ),
            ListTile(
              title: const Text('Qualquer'),
              onTap: () => Navigator.pop(context, ''),
            ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    onPicked(picked.isEmpty ? null : picked);
  }
}
