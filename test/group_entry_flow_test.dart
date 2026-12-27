import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/data/sample_data.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/account/data/play_profile_store.dart';
import 'package:scapematch/features/groups/data/fake_group_repository.dart';
import 'package:scapematch/features/groups/domain/entry_filters.dart';
import 'package:scapematch/features/groups/domain/group_outcomes.dart';

import 'support/pump_app.dart';

void main() {
  test('grupo existente continua aberto e reserva não começa sem entrar', () async {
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
  });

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
      entryRules: const GroupEntryRules(minAge: 25, maxAge: 40, genders: ['woman']),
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
    expect(find.text('Limpar filtros'), findsNothing);

    await tester.tap(find.text('Gênero'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mulher'));
    await tester.pumpAndSettle();

    expect(find.text('Limpar filtros'), findsOneWidget);
    await tester.tap(find.byKey(AppKeys.clearGroupFilters));
    await tester.pumpAndSettle();
    expect(find.text('Limpar filtros'), findsNothing);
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
      find.textContaining('Sem filtro, qualquer pessoa maior de 18 anos'),
      findsOneWidget,
    );
  });
}
