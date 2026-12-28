import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/app_scaffold.dart';
import 'package:scapematch/core/ui/scape_back_button.dart';
import 'package:scapematch/core/ui/example_data_banner.dart';
import 'package:scapematch/core/ui/option_sheet.dart';
import 'package:scapematch/features/analytics/venue_analytics.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/features/catalog/domain/player_range.dart';
import 'package:scapematch/features/catalog/presentation/open_day_block.dart';
import 'package:scapematch/features/catalog/presentation/open_slot_block.dart';
import 'package:scapematch/features/cities/presentation/city_selector.dart';
import 'package:scapematch/core/formatting/money_format.dart';
import 'package:scapematch/features/groups/domain/group_rules.dart';
import 'package:scapematch/features/auth/presentation/birth_date_gate.dart';
import 'package:scapematch/features/groups/presentation/create_group_view_model.dart';
import 'package:scapematch/features/groups/presentation/entry_filters_fields.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';
import 'package:scapematch/providers/repositories.dart';
import 'package:scapematch/features/social/domain/social_models.dart';
import 'package:scapematch/features/social/presentation/social_providers.dart';

class CreateGroupScreen extends ConsumerStatefulWidget {
  const CreateGroupScreen({super.key, this.prefilledRoomId});

  /// Sala já escolhida num cartão. A casa entra junto; o horário continua vazio.
  final String? prefilledRoomId;

  @override
  ConsumerState<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends ConsumerState<CreateGroupScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      ref
          .read(createGroupViewModelProvider.notifier)
          .loadInitial(roomId: widget.prefilledRoomId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(createGroupViewModelProvider);
    final now = ref.watch(clockProvider).now();
    final theme = Theme.of(context);
    final capacityMessage = _capacityMessage(state);
    final started = state.slotHasStarted(now);
    final joining = state.selectedOpening?.openGroupId != null;
    final houseClosed = state.house != null && !state.house!.receivesPayments;
    final priceClosed = state.room != null && !state.room!.pricePublished;
    final closed = houseClosed || priceClosed;

    return AppScaffold(
      desktopMaxWidth: 720,
      appBar: AppBar(
        leading: const ScapeBackButton(),
        title: const Text('Criar grupo'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          const ExampleDataBanner(),
          const SizedBox(height: 16),
          Text(
            'Você entra como a primeira pessoa. Escolha o mínimo para confirmar e o máximo do grupo, contando você.',
            style: theme.textTheme.bodyLarge?.copyWith(height: 1.35),
          ),
          const SizedBox(height: 16),
          CitySelector(
            onSelected: (city) {
              ref.read(createGroupViewModelProvider.notifier).selectCity(city);
            },
          ),
          if (state.loadingOptions) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(),
          ],
          const SizedBox(height: 16),
          _SelectionField(
            fieldKey: AppKeys.selectionField('house'),
            label: 'Casa de escape',
            value: state.house == null
                ? null
                : '${state.house!.name} · ${state.house!.neighborhood}',
            hint: state.cityId == null
                ? 'Escolha a cidade primeiro'
                : 'Escolha a casa',
            enabled: state.cityId != null && state.houses.isNotEmpty,
            onTap: () => _pickHouse(state),
          ),
          const SizedBox(height: 12),
          _SelectionField(
            fieldKey: AppKeys.selectionField('room'),
            label: 'Sala',
            value: state.room == null
                ? null
                : '${state.room!.name} · ${playerRangeLabel(minimum: state.room!.minimumPlayers, maximum: state.room!.capacity)}',
            hint: state.houseId == null
                ? 'Escolha a casa primeiro'
                : 'Escolha a sala',
            enabled: state.houseId != null && state.rooms.isNotEmpty,
            onTap: () => _pickRoom(state),
          ),
          const SizedBox(height: 12),
          OpenDayBlock(
            days: state.openDays,
            selected: state.selectedDay,
            loading: state.loadingOptions && state.houseId != null,
            emptyMessage: state.scheduleError
                ? 'Não foi possível carregar os horários desta casa.'
                : state.houseId == null
                ? 'Escolha a casa primeiro.'
                : 'Esta casa não tem dia com horário livre.',
            onSelected: state.houseId == null || state.loadingOptions
                ? null
                : (day) => ref
                      .read(createGroupViewModelProvider.notifier)
                      .selectDay(day),
          ),
          const SizedBox(height: 12),
          OpenSlotBlock(
            day: state.selectedDay,
            openings: state.openingsForSelectedDay,
            selectedSlotId: state.slotId,
            onSelected: state.selectedDay == null
                ? null
                : (opening) => ref
                      .read(createGroupViewModelProvider.notifier)
                      .selectSlot(opening.slot.id),
          ),
          const SizedBox(height: 20),
          Text(
            'Mínimo e máximo',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            state.room == null
                ? 'Escolha a sala para ver o mínimo e o máximo.'
                : GroupMessages.allowedTarget(
                    minimum: state.room!.minimumPlayers,
                    maximum: state.room!.capacity,
                  ),
            key: AppKeys.targetRange,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.35,
            ),
          ),
          if (state.room != null) ...[
            const SizedBox(height: 4),
            Text(
              GroupMessages.cancelWindowLabel(
                GroupMessages.cancelHours(state.room!.cancelWindow),
              ),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.35,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            'Mínimo para confirmar',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          Row(
            children: [
              IconButton(
                key: AppKeys.minimumPlayersDecrement,
                onPressed: state.canDecrementMinimum
                    ? () => ref
                          .read(createGroupViewModelProvider.notifier)
                          .setMinimumPlayers(state.minimumPlayers - 1)
                    : null,
                icon: const Icon(Icons.remove),
                tooltip: 'Diminuir o mínimo',
              ),
              Text(
                '${state.minimumPlayers}',
                key: AppKeys.minimumPlayersValue,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              IconButton(
                key: AppKeys.minimumPlayersIncrement,
                onPressed: state.canIncrementMinimum
                    ? () => ref
                          .read(createGroupViewModelProvider.notifier)
                          .setMinimumPlayers(state.minimumPlayers + 1)
                    : null,
                icon: const Icon(Icons.add),
                tooltip: 'Aumentar o mínimo',
              ),
            ],
          ),
          Text(
            'Máximo do grupo',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          Row(
            children: [
              IconButton(
                key: AppKeys.extraSpotsDecrement,
                onPressed: state.canDecrementExtraSpots
                    ? () => ref
                          .read(createGroupViewModelProvider.notifier)
                          .setExtraSpots(state.extraSpots - 1)
                    : null,
                icon: const Icon(Icons.remove),
                tooltip: 'Diminuir o máximo',
              ),
              Text(
                '${state.groupSize}',
                key: AppKeys.extraSpotsValue,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              IconButton(
                key: AppKeys.extraSpotsIncrement,
                onPressed: state.canIncrementExtraSpots
                    ? () => ref
                          .read(createGroupViewModelProvider.notifier)
                          .setExtraSpots(state.extraSpots + 1)
                    : null,
                icon: const Icon(Icons.add),
                tooltip: 'Aumentar o máximo',
              ),
            ],
          ),
          if (state.room != null) ...[
            const SizedBox(height: 8),
            Text(
              'Confirma com ${state.minimumPlayers} e segue aberto até ${state.groupSize}. '
              'A sala aceita de ${state.room!.minimumPlayers} a ${state.room!.capacity}.',
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.35),
            ),
          ],
          const SizedBox(height: 16),
          const _BringCrew(),
          if (capacityMessage != null) ...[
            const SizedBox(height: 8),
            Text(
              capacityMessage,
              key: AppKeys.capacityError,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.error,
                fontWeight: FontWeight.w700,
                height: 1.35,
              ),
            ),
          ],
          if (started) ...[
            const SizedBox(height: 8),
            Text(
              GroupMessages.alreadyStartedHint,
              key: AppKeys.createFailure,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.error,
                fontWeight: FontWeight.w700,
                height: 1.35,
              ),
            ),
          ],
          if (state.failure != null) ...[
            const SizedBox(height: 8),
            Text(
              GroupMessages.createFailure(state.failure!),
              key: AppKeys.createFailure,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.error,
                fontWeight: FontWeight.w700,
                height: 1.35,
              ),
            ),
          ],
          const SizedBox(height: 16),
          EntryFiltersFields(
            rules: state.entryRules,
            onChanged: (rules) => ref
                .read(createGroupViewModelProvider.notifier)
                .setEntryRules(rules),
          ),
        ],
      ),
      bottomBar: FilledButton(
        key: AppKeys.createSubmit,
        onPressed: closed || !state.canSubmitAt(now) ? null : _submit,
        child: state.submitting
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.4),
              )
            : Text(
                closed
                    ? reservasEmBreveLabel
                    : joining
                    ? 'Pagar e entrar'
                    : 'Criar grupo',
              ),
      ),
    );
  }

  String? _capacityMessage(CreateGroupState state) {
    return switch (state.sizeValidation) {
      GroupSizeValidation.valid => null,
      GroupSizeValidation.belowMinimum =>
        'O grupo precisa de pelo menos 2 pessoas, contando você.',
      GroupSizeValidation.belowRoomMinimum =>
        'Esta sala pede pelo menos ${state.room!.minimumPlayers} pessoas no grupo.',
      GroupSizeValidation.exceedsRoomCapacity =>
        '${state.groupSize} pessoas ultrapassa a capacidade da sala (${state.room!.capacity}).',
    };
  }

  Future<void> _pickHouse(CreateGroupState state) async {
    final house = await showOptionSheet<EscapeHouse>(
      context: context,
      title: 'Casa de escape',
      options: state.houses,
      idOf: (house) => house.id,
      labelOf: (house) => house.name,
      subtitleOf: (house) => house.neighborhood,
      emptyMessage: ref.read(backendPlanProvider).loadsSampleDatabase
          ? 'Não há casas de exemplo nesta cidade.'
          : 'Não há casas nesta cidade.',
    );
    if (house == null || !mounted) {
      return;
    }
    await ref.read(createGroupViewModelProvider.notifier).selectHouse(house.id);
  }

  Future<void> _pickRoom(CreateGroupState state) async {
    final room = await showOptionSheet<EscapeRoom>(
      context: context,
      title: 'Sala',
      options: state.rooms,
      idOf: (room) => room.id,
      labelOf: (room) => room.name,
      subtitleOf: (room) =>
          '${playerRangeLabel(minimum: room.minimumPlayers, maximum: room.capacity)} · ${room.durationMinutes} min · ${room.difficulty.labelPt} · ${formatPrice(room.priceCents)}',
    );
    if (room == null || !mounted) {
      return;
    }
    await ref.read(createGroupViewModelProvider.notifier).selectRoom(room.id);
  }

  Future<void> _submit() async {
    final allowed = await ensureAdultBirthDate(context, ref);
    if (!allowed || !mounted) {
      return;
    }
    final draft = ref.read(createGroupViewModelProvider);
    final houseId = draft.houseId;
    if (houseId != null) {
      recordBookingClick(venueId: houseId, roomId: draft.roomId);
    }
    final group = await ref
        .read(createGroupViewModelProvider.notifier)
        .submit();
    if (group == null || !mounted) {
      return;
    }
    // Substitui o formulário. O voltar do detalhe vai para a Home, e o
    // mesmo envio não fica disponível para criar o grupo de novo.
    context.pushReplacement('/groups/${group.id}');
  }
}

class _SelectionField extends StatelessWidget {
  const _SelectionField({
    required this.fieldKey,
    required this.label,
    required this.value,
    required this.hint,
    required this.enabled,
    required this.onTap,
  });

  final Key fieldKey;
  final String label;
  final String? value;
  final String hint;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final shown = value ?? hint;
    return Semantics(
      button: true,
      enabled: enabled,
      label: '$label. $shown',
      excludeSemantics: true,
      child: Material(
        color: scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        child: InkWell(
          key: fieldKey,
          borderRadius: BorderRadius.circular(16),
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        shown,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: value == null
                              ? scheme.onSurfaceVariant
                              : scheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.expand_more,
                  color: enabled ? scheme.primary : scheme.outline,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Quem já aceitou a turma senta junto. As vagas que sobram ficam abertas.
class _BringCrew extends ConsumerWidget {
  const _BringCrew();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(socialViewProvider).asData?.value;
    final crews = view?.readyCrews ?? const <CrewView>[];
    if (crews.isEmpty) {
      return const SizedBox.shrink();
    }
    final state = ref.watch(createGroupViewModelProvider);
    final theme = Theme.of(context);
    CrewView? selected;
    for (final crew in crews) {
      if (crew.id == state.crewId) {
        selected = crew;
      }
    }
    final names = selected == null || view == null
        ? ''
        : selected
              .companionsOf(view.me.id)
              .map((person) => person.displayName)
              .join(', ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Levar uma turma',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Quem já aceitou entra com você e paga a própria parte. O resto das vagas fica aberto para outras pessoas.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilterChip(
              label: const Text('Só eu'),
              selected: state.crewId == null,
              onSelected: (_) {
                ref.read(createGroupViewModelProvider.notifier).selectCrew();
              },
            ),
            for (final crew in crews)
              FilterChip(
                key: AppKeys.option('crew-${crew.id}'),
                label: Text(crew.name),
                selected: state.crewId == crew.id,
                onSelected: (_) {
                  ref
                      .read(createGroupViewModelProvider.notifier)
                      .selectCrew(crewId: crew.id, seats: crew.acceptedCount);
                },
              ),
          ],
        ),
        if (selected != null) ...[
          const SizedBox(height: 8),
          Text(
            '$names entram com você. Cada um paga a própria parte.',
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.35),
          ),
        ],
      ],
    );
  }
}
