import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/core/data/sample_data.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/core/geo/geo_point.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/account/data/play_profile_store.dart';
import 'package:scapematch/features/groups/data/fake_group_repository.dart';
import 'package:scapematch/features/groups/domain/entry_filters.dart';
import 'package:scapematch/features/groups/domain/group_outcomes.dart';
import 'package:scapematch/features/home/presentation/home_screen.dart';
import 'package:scapematch/features/map/data/user_location.dart';
import 'package:scapematch/features/map/presentation/map_tiles.dart';
import 'package:scapematch/providers/repositories.dart';

import 'support/memory_tiles.dart';
import 'support/pump_app.dart';

final _activeFilterCount = find.descendant(
  of: find.byKey(AppKeys.groupSearchFilters),
  matching: find.text('1'),
);

void main() {
  test(
    'grupo existente continua aberto e reserva não começa sem entrar',
    () async {
      final database = buildSampleDatabase(now: DateTime(2026, 6, 1, 12));
      final profiles = MemoryPlayProfileStore();
      final groups = FakeGroupRepository(
        database,
        clock: FixedClock(DateTime(2026, 6, 1, 12)),
        latency: Duration.zero,
        playProfiles: profiles,
      );
      final open = database.groups.firstWhere((group) => !group.isCancelled);
      expect(open.entryRules.isOpen, isTrue);

      final joined = await groups.join(
        open.id,
        participantUserId: 'user-sem-perfil',
        participantName: 'Sem perfil',
        markAsLocalUser: false,
      );
      expect(joined, isA<JoinSuccess>());
    },
  );

  test('filtro barra antes de qualquer pagamento e convidado também', () async {
    final clock = FixedClock(DateTime(2026, 6, 1, 12));
    final database = buildSampleDatabase(now: clock.now());
    final profiles = MemoryPlayProfileStore();
    final groups = FakeGroupRepository(
      database,
      clock: clock,
      latency: Duration.zero,
      playProfiles: profiles,
    );
    final group = database.groups.firstWhere(
      (item) => !item.isCancelled && item.openSeats > 1,
    );
    final index = database.groups.indexWhere((item) => item.id == group.id);
    database.groups[index] = group.copyWith(
      entryRules: const GroupEntryRules(
        minAge: 25,
        maxAge: 40,
        genders: ['woman'],
      ),
    );

    final missing = await groups.join(
      group.id,
      participantUserId: 'user-bia',
      participantName: 'Bia',
      markAsLocalUser: false,
    );
    expect(missing, isA<JoinFailure>());
    expect((missing as JoinFailure).reason, JoinFailureReason.entryMismatch);

    await profiles.save(
      'user-bia',
      PlayProfile(birthDate: DateTime(1996, 3, 4), gender: 'woman'),
    );
    final ok = await groups.join(
      group.id,
      participantUserId: 'user-bia',
      participantName: 'Bia',
      markAsLocalUser: false,
    );
    expect(ok, isA<JoinSuccess>());

    final guestBlocked = await groups.addGuest(
      group.id,
      actorUserId: 'user-bia',
      name: 'Convidada',
    );
    expect(guestBlocked, isA<AddGuestFailure>());

    final guestOk = await groups.addGuest(
      group.id,
      actorUserId: 'user-bia',
      name: 'Convidada',
      guestAge: 30,
      guestGender: 'woman',
    );
    expect(guestOk, isA<AddGuestSuccess>());
  });

  testWidgets('busca filtra grupos e limpa os filtros', (tester) async {
    await pumpScapeMatch(tester);
    await tester.pumpAndSettle();

    expect(find.byKey(AppKeys.groupSearchFilters), findsOneWidget);
    expect(find.text('Filtros'), findsOneWidget);
    expect(find.text('Gênero'), findsNothing);
    expect(find.text('Limpar filtros'), findsNothing);

    await tester.tap(find.byKey(AppKeys.groupSearchFilters));
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.groupSearchFilterPanel), findsOneWidget);
    await tester.tap(find.text('Mulher'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(AppKeys.applyGroupFilters));
    await tester.pumpAndSettle();

    expect(_activeFilterCount, findsOneWidget);
    await tester.tap(find.byKey(AppKeys.groupSearchFilters));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(AppKeys.clearGroupFilters));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(AppKeys.applyGroupFilters));
    await tester.pumpAndSettle();
    expect(_activeFilterCount, findsNothing);

    await tester.tap(find.byKey(AppKeys.groupSearchFilters));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Homem'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Fechar'));
    await tester.pumpAndSettle();
    expect(_activeFilterCount, findsNothing);
  });

  testWidgets('painel de filtros cabe em 360 px com texto grande e teclado', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpScapeMatch(tester, viewport: const Size(360, 640));
    await tester.tap(find.byKey(AppKeys.groupSearchFilters));
    await tester.pumpAndSettle();
    await tester.showKeyboard(find.byKey(AppKeys.groupSearchAge));
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(AppKeys.applyGroupFilters).hitTestable(), findsOneWidget);
    expect(
      tester.getSize(find.byKey(AppKeys.applyGroupFilters)).height,
      greaterThanOrEqualTo(48),
    );
  });

  testWidgets('sala, casa e mapa mostram o mesmo botão de filtros', (
    tester,
  ) async {
    await pumpScapeMatch(
      tester,
      overrides: [
        mapTileProvider.overrideWithValue(MemoryTileProvider()),
        userLocationSourceProvider.overrideWithValue(
          const FixedUserLocation.denied(GeoPoint(0, 0)),
        ),
      ],
    );
    final router = GoRouter.of(tester.element(find.byType(HomeScreen)));

    router.go('/rooms/${SampleIds.roomCwbCofre}/groups');
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.groupSearchFilters), findsOneWidget);

    router.go('/casa/${SampleIds.houseCwbRuaXv}');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(AppKeys.groupSearchFilters),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(AppKeys.groupSearchFilters), findsOneWidget);

    router.go('/');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(AppKeys.nearTab));
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.groupSearchFilters), findsOneWidget);
  });

  testWidgets('criar grupo mostra quem pode entrar', (tester) async {
    await pumpScapeMatch(tester);
    await tester.tap(find.byKey(AppKeys.createGroup));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(AppKeys.entryFilters),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(AppKeys.entryFilters), findsOneWidget);
    await tester.tap(find.byKey(AppKeys.entryFilters));
    await tester.pumpAndSettle();
    expect(find.text('Quem pode entrar'), findsOneWidget);
    expect(
      find.textContaining('Sem filtro, qualquer pessoa a partir de 13 anos'),
      findsOneWidget,
    );
  });
}
