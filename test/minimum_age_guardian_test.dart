import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/features/auth/presentation/birth_date_gate.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/app/retry.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/account/domain/current_user.dart';
import 'package:scapematch/features/auth/data/fake_auth_repository.dart';
import 'package:scapematch/features/auth/domain/guardian_consent.dart';
import 'package:scapematch/features/auth/presentation/complete_signup_screen.dart';
import 'package:scapematch/features/auth/presentation/signup_screen.dart';
import 'package:scapematch/features/groups/domain/group_rules.dart';
import 'package:scapematch/features/legal/legal_documents.dart';
import 'package:scapematch/providers/repositories.dart';

void main() {
  final now = DateTime(2026, 12, 29, 12);

  setUp(() => scapeUsesLiveBackend = false);
  tearDown(() => scapeUsesLiveBackend = false);

  test('12 anos fica de fora, 13 e 17 pedem responsável, 18 segue', () {
    expect(
      GroupRules.meetsMinimumAge(birthDate: DateTime(2014, 12, 30), now: now),
      isFalse,
    );
    expect(
      GroupRules.needsGuardian(birthDate: DateTime(2013, 12, 29), now: now),
      isTrue,
    );
    expect(
      GroupRules.needsGuardian(birthDate: DateTime(2009, 12, 29), now: now),
      isTrue,
    );
    expect(
      GroupRules.isAdult(birthDate: DateTime(2008, 12, 29), now: now),
      isTrue,
    );
    expect(
      accountAgeError(birthDate: DateTime(2014, 12, 30), now: now),
      LegalDocuments.under18,
    );
    expect(
      accountAgeError(birthDate: DateTime(2013, 12, 29), now: now),
      LegalDocuments.guardianRequired,
    );
    expect(
      accountAgeError(
        birthDate: DateTime(2009, 12, 29),
        now: now,
        guardian: const GuardianConsent(
          name: 'Helena',
          contact: '41999990000',
          confirmed: true,
        ),
      ),
      isNull,
    );
    expect(
      accountAgeError(birthDate: DateTime(2008, 12, 29), now: now),
      isNull,
    );
  });

  test('cadastro em memória recusa 12 e aceita 13 com responsável', () async {
    final repo = FakeAuthRepository(signedIn: null);
    expect(
      await repo.signUp(
        name: 'Lia',
        email: 'lia@exemplo.invalid',
        password: 'senha',
        birthDate: DateTime(2014, 12, 30),
        now: now,
        acceptedTerms: true,
      ),
      LegalDocuments.under18,
    );
    expect(
      await repo.signUp(
        name: 'Lia',
        email: 'lia13@exemplo.invalid',
        password: 'senha',
        birthDate: DateTime(2013, 12, 29),
        now: now,
        acceptedTerms: true,
      ),
      LegalDocuments.guardianRequired,
    );
    expect(
      await repo.signUp(
        name: 'Lia',
        email: 'lia13@exemplo.invalid',
        password: 'senha',
        birthDate: DateTime(2013, 12, 29),
        now: now,
        acceptedTerms: true,
        guardianName: 'Helena',
        guardianContact: '41999990000',
        guardianConfirmed: true,
      ),
      isNull,
    );
    expect(repo.signedInUser?.guardianName, 'Helena');
    final adult = FakeAuthRepository(signedIn: null);
    expect(
      await adult.signUp(
        name: 'Caio',
        email: 'caio@exemplo.invalid',
        password: 'senha',
        birthDate: DateTime(2008, 12, 29),
        now: now,
        acceptedTerms: true,
      ),
      isNull,
    );
    expect(adult.signedInUser?.guardianName, isNull);
  });

  test('conta antiga sem nascimento grava 17 com responsável uma vez', () async {
    final repo = FakeAuthRepository(
      signedIn: const CurrentUser(id: 'old-1', displayName: 'Ana'),
    );
    expect(
      await repo.saveBirthDate(birthDate: DateTime(2014, 1, 1), now: now),
      LegalDocuments.under18,
    );
    expect(
      await repo.saveBirthDate(
        birthDate: DateTime(2009, 12, 29),
        now: now,
        guardianName: 'Paulo',
        guardianContact: 'paulo@exemplo.invalid',
        guardianConfirmed: true,
      ),
      isNull,
    );
    expect(repo.signedInUser?.birthDate, DateTime(2009, 12, 29));
    expect(repo.signedInUser?.guardianContact, 'paulo@exemplo.invalid');
    expect(
      await repo.saveBirthDate(birthDate: DateTime(1990, 1, 1), now: now),
      'A data de nascimento já foi definida e não pode ser alterada.',
    );
  });

  testWidgets('cadastro mostra o responsável só de 13 a 17', (tester) async {
    await _pumpSignup(tester, now);
    await tester.enterText(find.byKey(AppKeys.signupBirthDay), '29');
    await tester.enterText(find.byKey(AppKeys.signupBirthMonth), '12');
    await tester.enterText(find.byKey(AppKeys.signupBirthYear), '2013');
    await tester.pump();
    expect(find.byKey(AppKeys.guardianName), findsOneWidget);

    await tester.enterText(find.byKey(AppKeys.signupBirthYear), '2008');
    await tester.pump();
    expect(find.byKey(AppKeys.guardianName), findsNothing);

    await tester.enterText(find.byKey(AppKeys.signupName), 'Bia');
    await tester.enterText(find.byKey(AppKeys.signupEmail), 'bia@exemplo.invalid');
    await tester.enterText(find.byKey(AppKeys.signupPassword), 'senha');
    await tester.enterText(find.byKey(AppKeys.signupBirthYear), '2014');
    await tester.ensureVisible(find.byKey(AppKeys.signupTerms));
    await tester.tap(find.byKey(AppKeys.signupTerms));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(AppKeys.signupSubmit));
    await tester.tap(find.byKey(AppKeys.signupSubmit));
    await tester.pumpAndSettle();
    expect(find.text(LegalDocuments.under18), findsOneWidget);
  });

  testWidgets('Google com 17 anos só conclui com o responsável', (tester) async {
    final auth = FakeAuthRepository(
      signedIn: const CurrentUser(
        id: 'google-teen',
        displayName: 'Ana',
        googleProfilePending: true,
      ),
    );
    await _pumpComplete(tester, auth, now);
    await tester.enterText(find.byKey(AppKeys.signupBirthDay), '29');
    await tester.enterText(find.byKey(AppKeys.signupBirthMonth), '12');
    await tester.enterText(find.byKey(AppKeys.signupBirthYear), '2009');
    await tester.pump();
    await tester.tap(find.byKey(AppKeys.signupTerms));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(AppKeys.completeSignup));
    await tester.pumpAndSettle();
    expect(find.text(LegalDocuments.guardianRequired), findsOneWidget);
    expect(auth.signedInUser?.googleProfilePending, isTrue);

    await tester.enterText(find.byKey(AppKeys.guardianName), 'Helena');
    await tester.enterText(find.byKey(AppKeys.guardianContact), '41988887777');
    await tester.tap(find.byKey(AppKeys.guardianConfirm));
    await tester.pump();
    await tester.tap(find.byKey(AppKeys.completeSignup));
    await tester.pumpAndSettle();
    expect(find.text('home-ok'), findsOneWidget);
    expect(auth.signedInUser?.guardianName, 'Helena');
  });

  testWidgets('conta antiga informa 18 anos sem pedir responsável', (tester) async {
    scapeUsesLiveBackend = true;
    final repo = FakeAuthRepository(
      signedIn: const CurrentUser(id: 'old-2', displayName: 'Ana'),
    );
    final result = ValueNotifier<bool?>(null);
    addTearDown(result.dispose);
    await tester.pumpWidget(
      ProviderScope(
        retry: noAutomaticRetry,
        overrides: [
          clockProvider.overrideWithValue(FixedClock(now)),
          authRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          home: Consumer(
            builder: (context, ref, _) {
              return TextButton(
                key: const Key('open-gate'),
                onPressed: () async {
                  result.value = await ensureAdultBirthDate(context, ref);
                },
                child: const Text('abrir'),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open-gate')));
    await tester.pump();
    await tester.enterText(find.byKey(AppKeys.birthGateDay), '29');
    await tester.enterText(find.byKey(AppKeys.birthGateMonth), '12');
    await tester.enterText(find.byKey(AppKeys.birthGateYear), '2008');
    await tester.pump();
    expect(find.byKey(AppKeys.guardianName), findsNothing);
    await tester.tap(find.byKey(AppKeys.birthGateConfirm));
    await tester.pump();
    await tester.tap(find.byKey(AppKeys.birthGateLockConfirm));
    await tester.pumpAndSettle();
    expect(result.value, isTrue);
    expect(repo.signedInUser?.birthDate, DateTime(2008, 12, 29));
    expect(repo.signedInUser?.guardianName, isNull);
  });

  test('conta antiga de 18 anos grava a data sem responsável', () async {
    final repo = FakeAuthRepository(
      signedIn: const CurrentUser(id: 'old-2', displayName: 'Ana'),
    );
    expect(
      await repo.saveBirthDate(birthDate: DateTime(2008, 12, 29), now: now),
      isNull,
    );
    expect(repo.signedInUser?.birthDate, DateTime(2008, 12, 29));
    expect(repo.signedInUser?.guardianName, isNull);
  });
}

Future<void> _pumpSignup(WidgetTester tester, DateTime now) async {
  tester.view.physicalSize = const Size(390, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final router = GoRouter(
    initialLocation: '/cadastro',
    routes: [
      GoRoute(path: '/cadastro', builder: (context, state) => const SignupScreen()),
      GoRoute(path: '/legal/:document', builder: (context, state) => const SizedBox.shrink()),
      GoRoute(path: '/', builder: (context, state) => const Text('home-ok')),
      GoRoute(path: '/login', builder: (context, state) => const Text('login-ok')),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: noAutomaticRetry,
      overrides: [
        clockProvider.overrideWithValue(FixedClock(now)),
        authRepositoryProvider.overrideWithValue(FakeAuthRepository(signedIn: null)),
      ],
      child: MaterialApp.router(
        theme: buildAppTheme(Brightness.light),
        locale: const Locale('pt', 'BR'),
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpComplete(
  WidgetTester tester,
  FakeAuthRepository auth,
  DateTime now,
) async {
  tester.view.physicalSize = const Size(390, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final router = GoRouter(
    initialLocation: '/cadastro/completar',
    routes: [
      GoRoute(path: '/', builder: (context, state) => const Text('home-ok')),
      GoRoute(
        path: '/cadastro/completar',
        builder: (context, state) => const CompleteSignupScreen(),
      ),
      GoRoute(path: '/legal/:document', builder: (context, state) => const SizedBox.shrink()),
      GoRoute(path: '/login', builder: (context, state) => const Text('login-ok')),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: noAutomaticRetry,
      overrides: [
        clockProvider.overrideWithValue(FixedClock(now)),
        authRepositoryProvider.overrideWithValue(auth),
      ],
      child: MaterialApp.router(
        theme: buildAppTheme(Brightness.light),
        locale: const Locale('pt', 'BR'),
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
}
