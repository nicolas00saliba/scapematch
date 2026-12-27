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
      padding: EdgeInsets.zero,
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _chip(
                    label: filters.age == null
                        ? 'Idade'
                        : '${filters.age} anos',
                    selected: filters.age != null,
                    onTap: () => _pickAge(context, ref, filters),
                  ),
                  const SizedBox(width: 8),
                  _chip(
                    label: filters.gender == null
                        ? 'Gênero'
                        : genderLabel(filters.gender!),
                    selected: filters.gender != null,
                    onTap: () => _pickChoice(
                      context,
                      title: 'Gênero',
                      choices: groupGenderChoices,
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
                  const SizedBox(width: 8),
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
                  const SizedBox(width: 8),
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
                  const SizedBox(width: 8),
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
                ],
              ),
            ),
          ),
          if (!filters.isEmpty)
            TextButton(
              key: AppKeys.clearGroupFilters,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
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
    return Builder(
      builder: (context) =>
          _chipBody(context, label: label, selected: selected, onTap: onTap),
    );
  }

  Widget _chipBody(
    BuildContext context, {
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Material(
        color: selected
            ? scheme.secondaryContainer
            : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                height: 1.1,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pickAge(
    BuildContext context,
    WidgetRef ref,
    GroupSearchFilters filters,
  ) async {
    final picked = await showDialog<SearchAgeInput>(
      context: context,
      builder: (context) => _SearchAgeDialog(initialAge: filters.age),
    );
    if (picked == null) return;
    final age = switch (picked) {
      SearchAgeCleared() => null,
      SearchAgeValue(:final age) => age,
      SearchAgeInvalid() => filters.age,
    };
    ref
        .read(groupSearchFiltersProvider.notifier)
        .set(
          GroupSearchFilters(
            age: age,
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

class _SearchAgeDialog extends StatefulWidget {
  const _SearchAgeDialog({required this.initialAge});

  final int? initialAge;

  @override
  State<_SearchAgeDialog> createState() => _SearchAgeDialogState();
}

class _SearchAgeDialogState extends State<_SearchAgeDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialAge?.toString() ?? '',
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Idade'),
      content: TextField(
        controller: _controller,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: 'Idade para achar grupo',
          hintText: '18 a 99',
          errorText: _error,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () {
            final parsed = parseSearchAge(_controller.text);
            if (parsed is SearchAgeInvalid) {
              setState(() => _error = parsed.message);
              return;
            }
            Navigator.pop(context, parsed);
          },
          child: const Text('Aplicar'),
        ),
      ],
    );
  }
}
