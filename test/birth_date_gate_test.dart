import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/retry.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/account/domain/current_user.dart';
import 'package:scapematch/features/auth/data/fake_auth_repository.dart';
import 'package:scapematch/features/auth/presentation/birth_date_gate.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';
import 'package:scapematch/features/legal/legal_documents.dart';
import 'package:scapematch/providers/repositories.dart';

void main() {
  final now = DateTime(2026, 11, 29);

  setUp(() => scapeUsesLiveBackend = false);
  tearDown(() => scapeUsesLiveBackend = false);

  test('grava a data uma vez e recusa menor ou troca', () async {
    final repo = FakeAuthRepository(
      signedIn: const CurrentUser(id: 'u1', displayName: 'Ana'),
    );
    expect(
      await repo.saveBirthDate(birthDate: DateTime(2015, 1, 1), now: now),
      LegalDocuments.under18,
    );
    expect(
      await repo.saveBirthDate(birthDate: DateTime(1990, 1, 15), now: now),
      isNull,
    );
    expect(repo.signedInUser?.birthDate, DateTime(1990, 1, 15));
    expect(
      await repo.saveBirthDate(birthDate: DateTime(1991, 2, 2), now: now),
      'A data de nascimento já foi definida e não pode ser alterada.',
    );
    expect(repo.signedInUser?.birthDate, DateTime(1990, 1, 15));
  });

  testWidgets('no modo de exemplo não pede a data', (tester) async {
    final result = ValueNotifier<bool?>(null);
    addTearDown(result.dispose);
    await _pump(tester, result: result);
    await tester.tap(find.byKey(const Key('open-gate')));
    await tester.pump();
    expect(find.byType(BirthDateGateDialog), findsNothing);
    expect(result.value, isTrue);
  });

  testWidgets('no modo ao vivo pede a data e cancela sem gravar', (
    tester,
  ) async {
    scapeUsesLiveBackend = true;
    final repo = FakeAuthRepository(
      signedIn: const CurrentUser(id: 'u1', displayName: 'Ana'),
    );
    final result = ValueNotifier<bool?>(null);
    addTearDown(result.dispose);
    await _pump(tester, repo: repo, result: result);
    await tester.tap(find.byKey(const Key('open-gate')));
    await tester.pump();
    expect(find.byType(BirthDateGateDialog), findsOneWidget);
    expect(find.text(GroupMessages.birthDateRequiredToJoin), findsOneWidget);
    await tester.tap(find.byKey(AppKeys.birthGateCancel));
    await tester.pump();
    expect(result.value, isFalse);
    expect(repo.signedInUser?.birthDate, isNull);
  });

  testWidgets('no modo ao vivo recusa menor e grava data válida', (
    tester,
  ) async {
    scapeUsesLiveBackend = true;
    final repo = FakeAuthRepository(
      signedIn: const CurrentUser(id: 'u1', displayName: 'Ana'),
    );
    final result = ValueNotifier<bool?>(null);
    addTearDown(result.dispose);
    await _pump(tester, repo: repo, result: result);
    await tester.tap(find.byKey(const Key('open-gate')));
    await tester.pump();
    await tester.enterText(find.byKey(AppKeys.birthGateDay), '1');
    await tester.enterText(find.byKey(AppKeys.birthGateMonth), '1');
    await tester.enterText(find.byKey(AppKeys.birthGateYear), '2015');
    await tester.tap(find.byKey(AppKeys.birthGateConfirm));
    await tester.pump();
    expect(find.text(LegalDocuments.under18), findsOneWidget);
    expect(result.value, isNull);
    expect(repo.signedInUser?.birthDate, isNull);

    await tester.enterText(find.byKey(AppKeys.birthGateYear), '1990');
    await tester.tap(find.byKey(AppKeys.birthGateConfirm));
    await tester.pump();
    expect(find.text('1 de janeiro de 1990'), findsOneWidget);
    expect(
      find.text('Esta data não poderá ser alterada depois.'),
      findsOneWidget,
    );
    expect(repo.signedInUser?.birthDate, isNull);
    expect(result.value, isNull);

    await tester.tap(find.byKey(AppKeys.birthGateLockBack));
    await tester.pump();
    expect(find.text('1 de janeiro de 1990'), findsNothing);
    expect(find.byType(BirthDateGateDialog), findsOneWidget);
    expect(repo.signedInUser?.birthDate, isNull);

    await tester.tap(find.byKey(AppKeys.birthGateConfirm));
    await tester.pump();
    await tester.tap(find.byKey(AppKeys.birthGateLockConfirm));
    await tester.pump();
    expect(result.value, isTrue);
    expect(repo.signedInUser?.birthDate, DateTime(1990, 1, 1));
    expect(find.byType(BirthDateGateDialog), findsNothing);
  });

  testWidgets('mostra a data por extenso e só grava depois da confirmação', (
    tester,
  ) async {
    scapeUsesLiveBackend = true;
    final repo = FakeAuthRepository(
      signedIn: const CurrentUser(id: 'u1', displayName: 'Ana'),
    );
    final result = ValueNotifier<bool?>(null);
    addTearDown(result.dispose);
    await _pump(tester, repo: repo, result: result);
    await tester.tap(find.byKey(const Key('open-gate')));
    await tester.pump();
    await tester.enterText(find.byKey(AppKeys.birthGateDay), '15');
    await tester.enterText(find.byKey(AppKeys.birthGateMonth), '1');
    await tester.enterText(find.byKey(AppKeys.birthGateYear), '1990');
    await tester.tap(find.byKey(AppKeys.birthGateConfirm));
    await tester.pump();
    expect(formatBirthDateLong(DateTime(1990, 1, 15)), '15 de janeiro de 1990');
    expect(find.text('15 de janeiro de 1990'), findsOneWidget);
    expect(
      find.textContaining('não poderá ser alterada depois'),
      findsOneWidget,
    );
    expect(repo.signedInUser?.birthDate, isNull);
  });

  testWidgets('quem já tem a data segue sem diálogo', (tester) async {
    scapeUsesLiveBackend = true;
    final repo = FakeAuthRepository(
      signedIn: CurrentUser(
        id: 'u1',
        displayName: 'Ana',
        birthDate: DateTime(1990, 1, 15),
      ),
    );
    final result = ValueNotifier<bool?>(null);
    addTearDown(result.dispose);
    await _pump(tester, repo: repo, result: result);
    await tester.tap(find.byKey(const Key('open-gate')));
    await tester.pump();
    expect(find.byType(BirthDateGateDialog), findsNothing);
    expect(result.value, isTrue);
  });
}

Future<void> _pump(
  WidgetTester tester, {
  FakeAuthRepository? repo,
  required ValueNotifier<bool?> result,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      retry: noAutomaticRetry,
      overrides: [
        authRepositoryProvider.overrideWithValue(
          repo ??
              FakeAuthRepository(
                signedIn: const CurrentUser(id: 'u1', displayName: 'Ana'),
              ),
        ),
      ],
      child: _Harness(result: result),
    ),
  );
}

class _Harness extends ConsumerWidget {
  const _Harness({required this.result});

  final ValueNotifier<bool?> result;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      home: Builder(
        builder: (context) {
          return Scaffold(
            body: TextButton(
              key: const Key('open-gate'),
              onPressed: () async {
                result.value = await ensureAdultBirthDate(context, ref);
              },
              child: const Text('Abrir'),
            ),
          );
        },
      ),
    );
  }
}
