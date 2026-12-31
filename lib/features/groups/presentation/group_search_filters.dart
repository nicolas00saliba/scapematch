import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/window_class.dart';
import 'package:scapematch/features/groups/domain/entry_filters.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/social/domain/social_models.dart';
import 'package:scapematch/features/social/presentation/social_providers.dart';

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

/// Um botão. As preferências da busca ficam no painel que ele abre.
class GroupSearchFilterBar extends ConsumerWidget {
  const GroupSearchFilterBar({super.key, this.includeCrewFilter = false});

  /// Na Home, o painel também guarda "Vagas para minha turma".
  final bool includeCrewFilter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filters = ref.watch(groupSearchFiltersProvider);
    final crewId = includeCrewFilter ? ref.watch(crewSpotFilterProvider) : null;
    final active = filters.activeCount + (crewId == null ? 0 : 1);
    final scheme = Theme.of(context).colorScheme;
    final label = active == 0 ? 'Filtros' : 'Filtros, $active ativos';

    return Align(
      alignment: Alignment.centerLeft,
      child: Semantics(
        button: true,
        label: label,
        child: Material(
          key: AppKeys.groupSearchFilters,
          color: scheme.surface,
          shape: StadiumBorder(
            side: BorderSide(
              color: active == 0 ? scheme.outlineVariant : scheme.primary,
            ),
          ),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () => _open(context, ref),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.tune, size: 22, color: scheme.primary),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Filtros',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (active > 0) ...[
                      const SizedBox(width: 8),
                      _CountBadge(count: active),
                    ],
                    const SizedBox(width: 2),
                    Icon(Icons.expand_more, size: 22, color: scheme.primary),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final applied = ref.read(groupSearchFiltersProvider);
    final crewId = includeCrewFilter ? ref.read(crewSpotFilterProvider) : null;
    final crews = includeCrewFilter
        ? ref.read(socialViewProvider).asData?.value?.readyCrews ??
              const <CrewView>[]
        : const <CrewView>[];
    final draft = _FilterDraft(filters: applied, crewId: crewId);

    final result = await _presentPanel(
      context,
      draft: draft,
      crews: crews,
      includeCrewFilter: includeCrewFilter,
    );
    if (result == null) return;
    ref.read(groupSearchFiltersProvider.notifier).set(result.filters);
    if (includeCrewFilter) {
      ref.read(crewSpotFilterProvider.notifier).select(result.crewId);
    }
  }
}

class _CountBadge extends StatelessWidget {
  const _CountBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Text(
        '$count',
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: scheme.onPrimaryContainer,
          fontWeight: FontWeight.w800,
          height: 1,
        ),
      ),
    );
  }
}

class _FilterDraft {
  const _FilterDraft({required this.filters, this.crewId});

  final GroupSearchFilters filters;
  final String? crewId;
}

Future<_FilterDraft?> _presentPanel(
  BuildContext context, {
  required _FilterDraft draft,
  required List<CrewView> crews,
  required bool includeCrewFilter,
}) {
  final panel = _GroupSearchFilterPanel(
    initial: draft,
    crews: crews,
    includeCrewFilter: includeCrewFilter,
  );
  if (isScapeDesktop(context)) {
    return showDialog<_FilterDraft>(
      context: context,
      useRootNavigator: true,
      builder: (context) {
        final height = MediaQuery.sizeOf(context).height;
        return Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 24,
          ),
          child: SizedBox(width: 480, height: height * 0.86, child: panel),
        );
      },
    );
  }
  return showModalBottomSheet<_FilterDraft>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    showDragHandle: true,
    builder: (context) {
      final media = MediaQuery.of(context);
      final available = media.size.height - media.viewInsets.bottom;
      return Padding(
        padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
        child: SizedBox(height: available * 0.92, child: panel),
      );
    },
  );
}

class _GroupSearchFilterPanel extends ConsumerStatefulWidget {
  const _GroupSearchFilterPanel({
    required this.initial,
    required this.crews,
    required this.includeCrewFilter,
  });

  final _FilterDraft initial;
  final List<CrewView> crews;
  final bool includeCrewFilter;

  @override
  ConsumerState<_GroupSearchFilterPanel> createState() =>
      _GroupSearchFilterPanelState();
}

class _GroupSearchFilterPanelState
    extends ConsumerState<_GroupSearchFilterPanel> {
  late final TextEditingController _age = TextEditingController(
    text: widget.initial.filters.age?.toString() ?? '',
  );
  late String? _gender = widget.initial.filters.gender;
  late String? _experience = widget.initial.filters.experience;
  late String? _language = widget.initial.filters.language;
  late String? _playStyle = widget.initial.filters.playStyle;
  late String? _crewId = widget.initial.crewId;
  String? _ageError;

  @override
  void dispose() {
    _age.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      key: AppKeys.groupSearchFilterPanel,
      color: theme.colorScheme.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Filtros',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Fechar',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Idade',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: AppKeys.groupSearchAge,
                    controller: _age,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    textInputAction: TextInputAction.done,
                    decoration: InputDecoration(
                      labelText: 'Idade para achar grupo',
                      hintText: '13 a 99',
                      errorText: _ageError,
                    ),
                    onChanged: (_) {
                      if (_ageError != null) setState(() => _ageError = null);
                    },
                  ),
                  const SizedBox(height: 16),
                  _ChoiceBlock(
                    title: 'Gênero',
                    choices: groupGenderChoices,
                    value: _gender,
                    onChanged: (value) => setState(() => _gender = value),
                  ),
                  _ChoiceBlock(
                    title: 'Experiência',
                    choices: experienceChoices,
                    value: _experience,
                    onChanged: (value) => setState(() => _experience = value),
                  ),
                  _ChoiceBlock(
                    title: 'Idioma',
                    choices: languageChoices,
                    value: _language,
                    onChanged: (value) => setState(() => _language = value),
                  ),
                  _ChoiceBlock(
                    title: 'Preferência de jogo',
                    choices: playStyleChoices,
                    value: _playStyle,
                    onChanged: (value) => setState(() => _playStyle = value),
                  ),
                  if (widget.includeCrewFilter) _crewBlock(theme),
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  TextButton(
                    key: AppKeys.clearGroupFilters,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: _clearDraft,
                    child: const Text('Limpar filtros'),
                  ),
                  FilledButton(
                    key: AppKeys.applyGroupFilters,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: _apply,
                    child: const Text('Aplicar filtros'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _crewBlock(ThemeData theme) {
    final crews =
        ref.watch(socialViewProvider).asData?.value?.readyCrews ?? widget.crews;
    if (crews.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Turma',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          FilterChip(
            key: AppKeys.crewVacancyFilter,
            label: const Text('Vagas para minha turma'),
            selected: _crewId != null,
            materialTapTargetSize: MaterialTapTargetSize.padded,
            onSelected: (_) => setState(() {
              if (_crewId != null) {
                _crewId = null;
                return;
              }
              _crewId = _largestCrew(crews).id;
            }),
          ),
          if (crews.length > 1 && _crewId != null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final crew in crews)
                  ChoiceChip(
                    label: Text(crew.name),
                    selected: crew.id == _crewId,
                    onSelected: (_) => setState(() => _crewId = crew.id),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  void _clearDraft() {
    setState(() {
      _age.clear();
      _ageError = null;
      _gender = null;
      _experience = null;
      _language = null;
      _playStyle = null;
      _crewId = null;
    });
  }

  void _apply() {
    final parsed = parseSearchAge(_age.text);
    if (parsed is SearchAgeInvalid) {
      setState(() => _ageError = parsed.message);
      return;
    }
    final age = switch (parsed) {
      SearchAgeCleared() => null,
      SearchAgeValue(:final age) => age,
      SearchAgeInvalid() => null,
    };
    Navigator.pop(
      context,
      _FilterDraft(
        filters: GroupSearchFilters(
          age: age,
          gender: _gender,
          experience: _experience,
          language: _language,
          playStyle: _playStyle,
        ),
        crewId: widget.includeCrewFilter ? _crewId : widget.initial.crewId,
      ),
    );
  }
}

class _ChoiceBlock extends StatelessWidget {
  const _ChoiceBlock({
    required this.title,
    required this.choices,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final List<(String, String)> choices;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilterChip(
                label: const Text('Qualquer'),
                selected: value == null,
                materialTapTargetSize: MaterialTapTargetSize.padded,
                onSelected: (_) => onChanged(null),
              ),
              for (final choice in choices)
                FilterChip(
                  label: Text(choice.$2),
                  selected: value == choice.$1,
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  onSelected: (_) => onChanged(choice.$1),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

CrewView _largestCrew(List<CrewView> crews) {
  var best = crews.first;
  for (final crew in crews) {
    if (crew.acceptedCount > best.acceptedCount) best = crew;
  }
  return best;
}
