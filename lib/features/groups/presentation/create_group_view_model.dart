import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/features/auth/presentation/auth_controller.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/features/catalog/domain/open_schedule.dart';
import 'package:scapematch/features/catalog/domain/open_slot.dart';
import 'package:scapematch/features/catalog/domain/time_slot.dart';
import 'package:scapematch/features/cities/domain/city.dart';
import 'package:scapematch/features/cities/presentation/selected_city_controller.dart';
import 'package:scapematch/features/groups/domain/create_group_request.dart';
import 'package:scapematch/features/groups/domain/entry_filters.dart';
import 'package:scapematch/features/groups/domain/party_companion.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/domain/group_outcomes.dart';
import 'package:scapematch/features/groups/domain/group_rules.dart';
import 'package:scapematch/features/home/presentation/home_cache.dart';
import 'package:scapematch/providers/repositories.dart';

/// Form state for "create a group".
///
/// [extraSpots] is the number of people still needed, not counting the
/// creator. [sizeValidation] compares that with the selected room.
class CreateGroupState {
  const CreateGroupState({
    required this.cityId,
    this.houses = const [],
    this.houseId,
    this.rooms = const [],
    this.roomId,
    this.openSlots = const [],
    this.selectedDay,
    this.slotId,
    this.scheduleError = false,
    this.extraSpots = 2,
    this.minimumPlayers = 2,
    this.crewId,
    this.crewSeats = 0,
    this.loadingOptions = false,
    this.submitting = false,
    this.failure,
    this.entryRules = GroupEntryRules.open,
  });

  final String? cityId;
  final List<EscapeHouse> houses;
  final String? houseId;
  final List<EscapeRoom> rooms;
  final String? roomId;
  final List<OpenSlot> openSlots;
  final DateTime? selectedDay;
  final String? slotId;
  final bool scheduleError;
  final int extraSpots;

  /// Mínimo para confirmar, contando quem cria.
  final int minimumPlayers;

  /// Turma que já senta na criação. Nulo quando a pessoa entra sozinha.
  final String? crewId;

  /// Pessoas aceitas na turma, contando quem cria. Zero sem turma.
  final int crewSeats;
  final bool loadingOptions;
  final bool submitting;
  final CreateGroupFailureReason? failure;

  /// Quem pode entrar. Aberto até o organizador escolher um filtro.
  final GroupEntryRules entryRules;

  EscapeHouse? get house => _byId(houses, houseId, (house) => house.id);

  EscapeRoom? get room => _byId(rooms, roomId, (room) => room.id);

  TimeSlot? get slot {
    return selectedOpening?.slot;
  }

  OpenSlot? get selectedOpening {
    for (final opening in openSlots) {
      if (opening.slot.id == slotId) return opening;
    }
    return null;
  }

  List<DateTime> get openDays => openDaysOf(openSlots);

  List<RoomOpenings> get openingsForSelectedDay {
    final day = selectedDay;
    if (day == null) return const [];
    final byRoom = <String, List<OpenSlot>>{};
    for (final opening in openSlots) {
      if (!sameCalendarDay(opening.day, day)) continue;
      byRoom.putIfAbsent(opening.slot.roomId, () => []).add(opening);
    }
    return [
      for (final room in rooms)
        if (byRoom[room.id] != null)
          RoomOpenings(room: room, slots: byRoom[room.id]!),
    ];
  }

  GroupSizeValidation get sizeValidation {
    final selected = room;
    if (selected == null) {
      return GroupSizeValidation.valid;
    }
    return GroupRules.validatePlayerBand(
      minimumPlayers: minimumPlayers,
      maximumPlayers: groupSize,
      roomMinimum: selected.minimumPlayers,
      roomCapacity: selected.capacity,
    );
  }

  bool get hasRequiredSelections =>
      cityId != null && houseId != null && roomId != null && slotId != null;

  bool canSubmitAt(DateTime now) {
    final selected = slot;
    final started =
        selected != null &&
        GroupRules.hasStarted(startsAt: selected.startsAt, now: now);
    return hasRequiredSelections &&
        sizeValidation == GroupSizeValidation.valid &&
        !started &&
        !submitting &&
        !loadingOptions;
  }

  bool slotHasStarted(DateTime now) {
    final selected = slot;
    if (selected == null) {
      return false;
    }
    return GroupRules.hasStarted(startsAt: selected.startsAt, now: now);
  }

  /// Piso do stepper. Com turma, sobra ao menos uma vaga para desconhecidos.
  int get extraFloor {
    final roomFloor = GroupRules.minimumExtraSpots(
      minimumPlayers: room?.minimumPlayers ?? GroupRules.minGroupSize,
    );
    if (crewSeats <= 1) {
      return roomFloor;
    }
    return crewSeats > roomFloor ? crewSeats : roomFloor;
  }

  bool get canDecrementExtraSpots => extraSpots > extraFloor;

  /// No fixed ceiling. The room capacity, via [GroupRules], is the limit
  /// once a room is selected. Before that, the stepper stays open.
  bool get canDecrementMinimum {
    final floor = room?.minimumPlayers ?? GroupRules.minGroupSize;
    return minimumPlayers > floor;
  }

  bool get canIncrementMinimum => minimumPlayers < groupSize;

  bool get canIncrementExtraSpots {
    final max = GroupRules.maxExtraSpots(roomCapacity: room?.capacity);
    if (max == null) {
      return true;
    }
    return extraSpots < max;
  }

  int get groupSize => 1 + extraSpots;

  CreateGroupState copyWith({
    String? cityId,
    bool clearCity = false,
    List<EscapeHouse>? houses,
    String? houseId,
    bool clearHouse = false,
    List<EscapeRoom>? rooms,
    String? roomId,
    bool clearRoom = false,
    List<OpenSlot>? openSlots,
    DateTime? selectedDay,
    bool clearDay = false,
    String? slotId,
    bool clearSlot = false,
    bool? scheduleError,
    bool clearScheduleError = false,
    int? extraSpots,
    int? minimumPlayers,
    String? crewId,
    bool clearCrew = false,
    int? crewSeats,
    bool? loadingOptions,
    bool? submitting,
    CreateGroupFailureReason? failure,
    bool clearFailure = false,
    GroupEntryRules? entryRules,
  }) {
    return CreateGroupState(
      cityId: clearCity ? null : (cityId ?? this.cityId),
      houses: houses ?? this.houses,
      houseId: clearHouse ? null : (houseId ?? this.houseId),
      rooms: rooms ?? this.rooms,
      roomId: clearRoom ? null : (roomId ?? this.roomId),
      openSlots: openSlots ?? this.openSlots,
      selectedDay: clearDay ? null : (selectedDay ?? this.selectedDay),
      slotId: clearSlot ? null : (slotId ?? this.slotId),
      scheduleError: clearScheduleError
          ? false
          : (scheduleError ?? this.scheduleError),
      extraSpots: extraSpots ?? this.extraSpots,
      minimumPlayers: minimumPlayers ?? this.minimumPlayers,
      crewId: clearCrew ? null : (crewId ?? this.crewId),
      crewSeats: clearCrew ? 0 : (crewSeats ?? this.crewSeats),
      loadingOptions: loadingOptions ?? this.loadingOptions,
      submitting: submitting ?? this.submitting,
      failure: clearFailure ? null : (failure ?? this.failure),
      entryRules: entryRules ?? this.entryRules,
    );
  }
}

T? _byId<T>(List<T> items, String? id, String Function(T item) idOf) {
  if (id == null) {
    return null;
  }
  for (final item in items) {
    if (idOf(item) == id) {
      return item;
    }
  }
  return null;
}

/// View model of the create-group form.
///
/// The screen calls [loadInitial] when it opens. Changing the city, house,
/// or room clears the choices that depended on the previous one.
class CreateGroupViewModel extends Notifier<CreateGroupState> {
  int _generation = 0;

  @override
  CreateGroupState build() {
    return CreateGroupState(cityId: ref.read(selectedCityIdProvider));
  }

  Future<void> loadInitial({String? roomId}) async {
    await _loadHouses(state.cityId);
    if (roomId == null || !ref.mounted) {
      return;
    }
    await _prefillRoom(roomId);
  }

  /// Casa e sala do cartão. O horário fica para a pessoa escolher.
  Future<void> _prefillRoom(String roomId) async {
    // O spinner precisa existir antes do await. Sem um frame agendado, o
    // teste (e a tela) acham que o formulário já terminou de carregar.
    final generation = ++_generation;
    state = state.copyWith(loadingOptions: true, clearFailure: true);
    final listing = await ref.read(catalogRepositoryProvider).findRoom(roomId);
    if (!ref.mounted || generation != _generation) {
      return;
    }
    if (listing == null || listing.cityId != state.cityId) {
      state = state.copyWith(loadingOptions: false);
      return;
    }
    final rooms = await ref
        .read(catalogRepositoryProvider)
        .listRoomsByHouse(listing.houseId);
    if (!ref.mounted || generation != _generation) {
      return;
    }
    final known = rooms.any((room) => room.id == roomId);
    if (!known) {
      state = state.copyWith(loadingOptions: false);
      return;
    }
    final openSlots = await _openSlots(listing.houseId);
    if (!ref.mounted || generation != _generation) {
      return;
    }
    state = state.copyWith(
      houseId: listing.houseId,
      rooms: rooms,
      roomId: roomId,
      openSlots: openSlots ?? const [],
      scheduleError: openSlots == null,
      clearDay: true,
      clearSlot: true,
      loadingOptions: false,
    );
  }

  Future<void> selectCity(City city) async {
    ref.read(selectedCityIdProvider.notifier).select(city.id);
    await _loadHouses(city.id);
  }

  Future<void> selectHouse(String houseId) async {
    final generation = ++_generation;
    state = state.copyWith(
      houseId: houseId,
      rooms: const [],
      clearRoom: true,
      openSlots: const [],
      clearDay: true,
      clearSlot: true,
      clearScheduleError: true,
      loadingOptions: true,
      clearFailure: true,
    );
    final rooms = await ref
        .read(catalogRepositoryProvider)
        .listRoomsByHouse(houseId);
    if (!ref.mounted || generation != _generation) {
      return;
    }
    final openSlots = await _openSlots(houseId);
    if (!ref.mounted || generation != _generation) {
      return;
    }
    state = state.copyWith(
      rooms: rooms,
      openSlots: openSlots ?? const [],
      scheduleError: openSlots == null,
      loadingOptions: false,
    );
  }

  Future<void> selectRoom(String roomId) async {
    state = state.copyWith(roomId: roomId, clearSlot: true, clearFailure: true);
    _fitBandToRoom();
  }

  void selectDay(DateTime day) {
    state = state.copyWith(
      selectedDay: day,
      clearSlot: true,
      clearFailure: true,
    );
  }

  void selectSlot(String slotId) {
    OpenSlot? opening;
    for (final item in state.openSlots) {
      if (item.slot.id == slotId) {
        opening = item;
        break;
      }
    }
    if (opening == null) return;
    final roomChanged = state.roomId != opening.slot.roomId;
    state = state.copyWith(
      roomId: opening.slot.roomId,
      selectedDay: opening.day,
      slotId: slotId,
      clearFailure: true,
    );
    if (roomChanged) _fitBandToRoom();
  }

  void _fitBandToRoom() {
    final selected = state.room;
    final roomFloor = GroupRules.minimumExtraSpots(
      minimumPlayers: selected?.minimumPlayers ?? GroupRules.minGroupSize,
    );
    final floor = state.crewSeats > roomFloor ? state.crewSeats : roomFloor;
    final spots = state.extraSpots < floor ? floor : state.extraSpots;
    final roomMin = selected?.minimumPlayers ?? GroupRules.minGroupSize;
    var minimum = state.minimumPlayers < roomMin
        ? roomMin
        : state.minimumPlayers;
    final size = 1 + spots;
    if (minimum > size) minimum = size;
    state = state.copyWith(extraSpots: spots, minimumPlayers: minimum);
  }

  Future<List<OpenSlot>?> _openSlots(String houseId) async {
    try {
      return await ref
          .read(catalogRepositoryProvider)
          .listOpenSlots(houseId, now: ref.read(clockProvider).now());
    } catch (_) {
      return null;
    }
  }

  void setExtraSpots(int value) {
    var spots = GroupRules.clampExtraSpots(
      value,
      roomCapacity: state.room?.capacity,
      minimumPlayers: state.room?.minimumPlayers ?? GroupRules.minGroupSize,
    );
    if (spots < state.extraFloor) {
      spots = state.extraFloor;
    }
    var minimum = state.minimumPlayers;
    if (minimum > 1 + spots) {
      minimum = 1 + spots;
    }
    state = state.copyWith(
      extraSpots: spots,
      minimumPlayers: minimum,
      clearFailure: true,
    );
  }

  void setEntryRules(GroupEntryRules rules) {
    state = state.copyWith(entryRules: rules, clearFailure: true);
  }

  void setMinimumPlayers(int value) {
    final floor = state.room?.minimumPlayers ?? GroupRules.minGroupSize;
    var minimum = value < floor ? floor : value;
    if (minimum > state.groupSize) {
      minimum = state.groupSize;
    }
    state = state.copyWith(minimumPlayers: minimum, clearFailure: true);
  }

  /// [seats] conta quem cria. Nulo tira a turma e volta ao piso da sala.
  void selectCrew({String? crewId, int seats = 0}) {
    state = state.copyWith(
      crewId: crewId,
      clearCrew: crewId == null,
      crewSeats: seats,
      clearFailure: true,
    );
    if (state.extraSpots < state.extraFloor) {
      final spots = state.extraFloor;
      var minimum = state.minimumPlayers;
      if (minimum > 1 + spots) {
        minimum = 1 + spots;
      }
      state = state.copyWith(extraSpots: spots, minimumPlayers: minimum);
    }
  }

  /// Returns the created group, or null when the form is not valid.
  Future<Group?> submit() async {
    final now = ref.read(clockProvider).now();
    if (!state.canSubmitAt(now)) {
      return null;
    }
    final user = ref.read(authSessionProvider);
    if (user == null) {
      return null;
    }
    state = state.copyWith(submitting: true, clearFailure: true);
    final existing = state.selectedOpening?.openGroupId;
    if (existing != null) {
      final joined = await ref
          .read(groupRepositoryProvider)
          .join(
            existing,
            participantUserId: user.id,
            participantName: user.displayName,
          );
      if (!ref.mounted) return null;
      switch (joined) {
        case JoinSuccess(:final group):
          state = state.copyWith(submitting: false);
          refreshHomeAfterMembership(ref);
          return group;
        case JoinFailure():
          state = state.copyWith(
            submitting: false,
            failure: CreateGroupFailureReason.duplicateSession,
          );
          return null;
      }
    }
    final rulesError = validateEntryRules(state.entryRules);
    if (rulesError != null) {
      state = state.copyWith(
        submitting: false,
        failure: CreateGroupFailureReason.entryRulesInvalid,
      );
      return null;
    }
    if (!state.entryRules.isOpen) {
      final profile = await ref
          .read(playProfileStoreProvider)
          .load(user.id, birthDate: user.birthDate);
      if (!ref.mounted) return null;
      final block = entryBlockReason(
        rules: state.entryRules,
        profile: profile,
        now: now,
      );
      if (block != null) {
        state = state.copyWith(
          submitting: false,
          failure: CreateGroupFailureReason.entryMismatch,
        );
        return null;
      }
    }
    final crewId = state.crewId;
    final companions = crewId == null
        ? const <PartyCompanion>[]
        : ref
              .read(socialRepositoryProvider)
              .companionsForCrew(actorId: user.id, crewId: crewId);
    if (crewId != null && companions.isEmpty) {
      state = state.copyWith(
        submitting: false,
        failure: CreateGroupFailureReason.companionUnavailable,
      );
      return null;
    }
    final result = await ref
        .read(groupRepositoryProvider)
        .create(
          CreateGroupRequest(
            cityId: state.cityId!,
            houseId: state.houseId!,
            roomId: state.roomId!,
            slotId: state.slotId!,
            extraSpots: state.extraSpots,
            minimumPlayers: state.minimumPlayers,
            creatorUserId: user.id,
            creatorDisplayName: user.displayName,
            companions: companions,
            entryRules: state.entryRules,
          ),
        );
    if (!ref.mounted) {
      return null;
    }
    switch (result) {
      case CreateGroupSuccess(:final group):
        state = state.copyWith(submitting: false);
        // A aba Meus grupos continua montada no shell. Sem invalidar os dois,
        // ela mostra a lista de antes da criação.
        refreshHomeAfterMembership(ref);
        return group;
      case CreateGroupFailure(:final reason):
        state = state.copyWith(submitting: false, failure: reason);
        return null;
    }
  }

  Future<void> _loadHouses(String? cityId) async {
    final generation = ++_generation;
    final extraSpots = state.extraSpots;
    state = CreateGroupState(
      cityId: cityId,
      extraSpots: extraSpots,
      loadingOptions: cityId != null,
    );
    if (cityId == null) {
      return;
    }
    final houses = await ref
        .read(catalogRepositoryProvider)
        .listHousesByCity(cityId);
    if (!ref.mounted || generation != _generation) {
      return;
    }
    state = state.copyWith(houses: houses, loadingOptions: false);
  }
}

final createGroupViewModelProvider =
    NotifierProvider.autoDispose<CreateGroupViewModel, CreateGroupState>(
      CreateGroupViewModel.new,
    );
