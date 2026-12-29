import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/data/sample_data.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/account/data/play_profile_store.dart';
import 'package:scapematch/features/account/presentation/play_profile_fields.dart';
import 'package:scapematch/features/catalog/presentation/house_profile_screen.dart';
import 'package:scapematch/features/catalog/presentation/room_groups_screen.dart';
import 'package:scapematch/features/groups/data/fake_group_repository.dart';
import 'package:scapematch/features/groups/data/group_rpc_errors.dart';
import 'package:scapematch/features/groups/domain/create_group_request.dart';
import 'package:scapematch/features/groups/domain/entry_filters.dart';
import 'package:scapematch/features/groups/domain/group_outcomes.dart';
import 'package:scapematch/features/groups/presentation/add_guest_sheet.dart';
import 'package:scapematch/features/groups/presentation/create_group_view_model.dart';
import 'package:scapematch/features/groups/presentation/edit_group_sheet.dart';
import 'package:scapematch/features/groups/presentation/group_search_filters.dart';
import 'package:scapematch/features/map/presentation/nearby_screen.dart';
import 'package:scapematch/providers/repositories.dart';

import 'support/sample_clock.dart';

void main() {
  test('prefiro não informar não entra no filtro do grupo', () {
    expect(
      validateEntryRules(const GroupEntryRules(genders: ['prefer_not'])),
      isNotNull,
    );
    expect(
      validateEntryRules(const GroupEntryRules(genders: ['woman'])),
      isNull,
    );
  });

  test('criação e edição mapeiam erro de filtro', () {
    expect(
      createGroupFailure('P0001 entry_rules_invalid'),
      CreateGroupFailureReason.entryRulesInvalid,
    );
    expect(
      createGroupFailure('entry_gender_mismatch'),
      CreateGroupFailureReason.entryMismatch,
    );
    expect(
      partyCreateFailure('entry_age_required'),
      CreateGroupFailureReason.entryMismatch,
    );
    expect(
      editFailure('entry_rules_invalid'),
      EditGroupFailureReason.entryRulesInvalid,
    );
    expect(
      editFailure('entry_gender_mismatch'),
      EditGroupFailureReason.entryMismatch,
    );
  });

  test(
    'repositório de exemplo recusa filtro inválido com o motivo certo',
    () async {
      final clock = FixedClock(sampleNow);
      final database = buildSampleDatabase(now: clock.now());
      final groups = FakeGroupRepository(
        database,
        clock: clock,
        latency: Duration.zero,
      );
      final house = database.houses.firstWhere(
        (item) => item.id == SampleIds.houseCwbRuaXv,
      );
      final room = database.rooms.firstWhere(
        (item) => item.id == SampleIds.roomCwbCofre,
      );
      final taken = {
        for (final group in database.groups)
          if (!group.isCancelled) group.slotId,
      };
      final slot = database.slots.firstWhere(
        (item) =>
            item.roomId == room.id &&
            item.active &&
            item.startsAt.isAfter(clock.now()) &&
            !taken.contains(item.id),
      );
      final created = await groups.create(
        CreateGroupRequest(
          cityId: house.cityId,
          houseId: house.id,
          roomId: room.id,
          slotId: slot.id,
          extraSpots: 2,
          creatorUserId: 'user-ana',
          creatorDisplayName: 'Ana',
          entryRules: const GroupEntryRules(minAge: 16),
        ),
      );
      expect(created, isA<CreateGroupFailure>());
      expect(
        (created as CreateGroupFailure).reason,
        CreateGroupFailureReason.entryRulesInvalid,
      );
    },
  );

  test('idade da busca aceita 18 a 99 e campo vazio limpa', () {
    expect(parseSearchAge(''), isA<SearchAgeCleared>());
    expect(parseSearchAge('  '), isA<SearchAgeCleared>());
    expect(parseSearchAge('18'), isA<SearchAgeValue>());
    expect((parseSearchAge('18') as SearchAgeValue).age, 18);
    expect((parseSearchAge('99') as SearchAgeValue).age, 99);
    expect(parseSearchAge('17'), isA<SearchAgeInvalid>());
    expect(parseSearchAge('100'), isA<SearchAgeInvalid>());
    expect(parseSearchAge('abc'), isA<SearchAgeInvalid>());
  });

  test('criar grupo valida o filtro antes de enviar', () async {
    final container = ProviderContainer(
      overrides: [clockProvider.overrideWithValue(FixedClock(sampleNow))],
    );
    addTearDown(container.dispose);
    container.listen(createGroupViewModelProvider, (_, _) {});
    final model = container.read(createGroupViewModelProvider.notifier);
    await model.loadInitial(roomId: SampleIds.roomCwbCofre);
    final state = container.read(createGroupViewModelProvider);
    final opening = state.openSlots.firstWhere(
      (item) =>
          item.openGroupId == null &&
          item.slot.roomId == SampleIds.roomCwbCofre,
    );
    model.selectSlot(opening.slot.id);
    model.setEntryRules(const GroupEntryRules(minAge: 16));
    expect(await model.submit(), isNull);
    expect(
      container.read(createGroupViewModelProvider).failure,
      CreateGroupFailureReason.entryRulesInvalid,
    );

    model.setEntryRules(const GroupEntryRules(genders: ['woman']));
    expect(await model.submit(), isNull);
    expect(
      container.read(createGroupViewModelProvider).failure,
      CreateGroupFailureReason.entryMismatch,
    );
  });

  test('filtro da busca atualiza sala, casa e mapa depois da carga', () async {
    final container = ProviderContainer(
      overrides: [clockProvider.overrideWithValue(FixedClock(sampleNow))],
    );
    addTearDown(container.dispose);
    final database = container.read(fakeDatabaseProvider);
    final group = database.groups.firstWhere(
      (item) =>
          item.cityId == SampleIds.curitiba &&
          !item.isCancelled &&
          item.roomId == SampleIds.roomCwbCofre,
    );
    final index = database.groups.indexWhere((item) => item.id == group.id);
    database.groups[index] = group.copyWith(
      entryRules: const GroupEntryRules(genders: ['man']),
    );

    container.listen(roomGroupsProvider(group.roomId), (_, _) {});
    container.listen(houseProfileProvider(group.houseId), (_, _) {});
    container.listen(nearbyCatalogProvider, (_, _) {});

    final roomBefore = await container.read(
      roomGroupsProvider(group.roomId).future,
    );
    expect(roomBefore.any((item) => item.id == group.id), isTrue);
    final houseBefore = await container.read(
      houseProfileProvider(group.houseId).future,
    );
    expect(houseBefore!.groups.any((item) => item.id == group.id), isTrue);
    final nearbyBefore = await container.read(nearbyCatalogProvider.future);
    expect(nearbyBefore.groups.any((item) => item.id == group.id), isTrue);

    container
        .read(groupSearchFiltersProvider.notifier)
        .set(const GroupSearchFilters(gender: 'woman'));

    final roomAfter = await container.read(
      roomGroupsProvider(group.roomId).future,
    );
    expect(roomAfter.any((item) => item.id == group.id), isFalse);
    final houseAfter = await container.read(
      houseProfileProvider(group.houseId).future,
    );
    expect(houseAfter!.groups.any((item) => item.id == group.id), isFalse);
    final nearbyAfter = await container.read(nearbyCatalogProvider.future);
    expect(nearbyAfter.groups.any((item) => item.id == group.id), isFalse);
  });

  testWidgets('aplicar idade vazia limpa só a idade e recusa fora de 18 a 99', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) {
                final filters = ref.watch(groupSearchFiltersProvider);
                return Column(
                  children: [
                    const GroupSearchFilterBar(),
                    Text('idade:${filters.age ?? 'nenhuma'}'),
                    Text('genero:${filters.gender ?? 'nenhum'}'),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(GroupSearchFilterBar)),
    );
    container
        .read(groupSearchFiltersProvider.notifier)
        .set(const GroupSearchFilters(age: 30, gender: 'woman'));
    await tester.pump();

    await tester.tap(find.byKey(AppKeys.groupSearchFilters));
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.groupSearchAge), findsOneWidget);
    await tester.enterText(find.byKey(AppKeys.groupSearchAge), '12');
    await tester.tap(find.byKey(AppKeys.applyGroupFilters));
    await tester.pumpAndSettle();
    expect(find.text('A idade fica entre 18 e 99.'), findsOneWidget);
    expect(find.text('idade:30'), findsOneWidget);

    await tester.enterText(find.byKey(AppKeys.groupSearchAge), '');
    await tester.tap(find.byKey(AppKeys.applyGroupFilters));
    await tester.pumpAndSettle();
    expect(find.text('idade:nenhuma'), findsOneWidget);
    expect(find.text('genero:woman'), findsOneWidget);
  });

  testWidgets('folha do convidado rola com o teclado aberto', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 640),
            viewInsets: EdgeInsets.only(bottom: 280),
          ),
          child: const Scaffold(
            body: AddGuestSheet(
              rules: GroupEntryRules(
                minAge: 21,
                maxAge: 40,
                genders: ['woman', 'man'],
                experiences: ['first_time'],
                languages: ['pt'],
                playStyles: ['relaxed'],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -240),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(AppKeys.guestSubmit), findsOneWidget);
  });

  testWidgets('completar perfil rola, mostra carga e erro ao salvar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = _FailingThenSlowStore();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [playProfileStoreProvider.overrideWithValue(store)],
        child: MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 640),
              viewInsets: EdgeInsets.only(bottom: 280),
            ),
            child: Scaffold(
              body: Consumer(
                builder: (context, ref, _) => TextButton(
                  onPressed: () => ensurePlayProfileForGroup(
                    context,
                    ref,
                    const GroupEntryRules(
                      genders: ['woman'],
                      experiences: ['experienced'],
                      languages: ['pt'],
                      playStyles: ['focused'],
                    ),
                  ),
                  child: const Text('abrir'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(SingleChildScrollView), findsWidgets);

    await tester.tap(find.text('Salvar e continuar'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    store.fail.complete();
    await tester.pumpAndSettle();
    expect(
      find.text('Não foi possível salvar. Tente de novo.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Salvar e continuar'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    store.succeed.complete();
    await tester.pumpAndSettle();
    expect(find.text('Salvar e continuar'), findsNothing);
  });

  testWidgets('editar grupo recusa faixa inválida antes de salvar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final group = buildSampleDatabase(now: sampleNow).groups
        .firstWhere((item) => item.id == SampleIds.groupCwbCofreAlmost);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [clockProvider.overrideWithValue(FixedClock(sampleNow))],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showEditGroupSheet(context, group: group),
                child: const Text('editar'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('editar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(AppKeys.entryFilters));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(AppKeys.entryMinAge), '16');
    await tester.ensureVisible(find.byKey(AppKeys.editSave));
    await tester.tap(find.byKey(AppKeys.editSave));
    await tester.pumpAndSettle();
    expect(find.text('A idade mínima fica entre 18 e 99.'), findsOneWidget);
  });
}

class _FailingThenSlowStore implements PlayProfileStore {
  final fail = Completer<void>();
  final succeed = Completer<void>();
  var _attempts = 0;

  @override
  Future<PlayProfile> load(String userId, {DateTime? birthDate}) async {
    return PlayProfile(birthDate: birthDate);
  }

  @override
  Future<void> save(String userId, PlayProfile profile) async {
    _attempts += 1;
    if (_attempts == 1) {
      await fail.future;
      throw StateError('falha');
    }
    await succeed.future;
  }
}
