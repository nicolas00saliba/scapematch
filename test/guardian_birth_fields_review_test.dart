import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/app/retry.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/account/domain/current_user.dart';
import 'package:scapematch/features/auth/data/fake_auth_repository.dart';
import 'package:scapematch/features/auth/presentation/birth_date_gate.dart';
import 'package:scapematch/features/auth/presentation/complete_signup_screen.dart';
import 'package:scapematch/features/auth/presentation/signup_screen.dart';
import 'package:scapematch/providers/repositories.dart';

void main() {
  final now = DateTime(2026, 12, 29, 12);

  setUp(() => scapeUsesLiveBackend = false);
  tearDown(() => scapeUsesLiveBackend = false);

  testWidgets('cadastro mostra o responsável ao corrigir o dia na borda dos 18', (
    tester,
  ) async {
    await _pumpSignup(tester, now);
    await tester.enterText(find.byKey(AppKeys.signupBirthYear), '2008');
    await tester.pump();
    expect(find.byKey(AppKeys.guardianName), findsNothing);

    await tester.enterText(find.byKey(AppKeys.signupBirthMonth), '12');
    await tester.enterText(find.byKey(AppKeys.signupBirthDay), '30');
    await tester.pump();
    expect(find.byKey(AppKeys.guardianName), findsOneWidget);

    await tester.enterText(find.byKey(AppKeys.signupBirthDay), '29');
    await tester.pump();
    expect(find.byKey(AppKeys.guardianName), findsNothing);
  });

  testWidgets('Google mostra o responsável ao corrigir o mês na borda dos 13', (
    tester,
  ) async {
    final auth = FakeAuthRepository(
      signedIn: const CurrentUser(
        id: 'google-borda',
        displayName: 'Ana',
        googleProfilePending: true,
      ),
    );
    await _pumpComplete(tester, auth, now);
    await tester.enterText(find.byKey(AppKeys.signupBirthYear), '2013');
    await tester.pump();
    expect(find.byKey(AppKeys.guardianName), findsNothing);

    await tester.enterText(find.byKey(AppKeys.signupBirthDay), '30');
    await tester.enterText(find.byKey(AppKeys.signupBirthMonth), '12');
    await tester.pump();
    expect(find.byKey(AppKeys.guardianName), findsNothing);

    await tester.enterText(find.byKey(AppKeys.signupBirthMonth), '11');
    await tester.pump();
    expect(find.byKey(AppKeys.guardianName), findsOneWidget);
  });

  testWidgets('portão com nascimento salvo trava a data e usa essa data', (
    tester,
  ) async {
    scapeUsesLiveBackend = true;
    final repo = FakeAuthRepository(
      signedIn: CurrentUser(
        id: 'teen-salvo',
        displayName: 'Ana',
        birthDate: DateTime(2009, 12, 30),
      ),
    );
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
                onPressed: () => ensureAdultBirthDate(context, ref),
                child: const Text('abrir'),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open-gate')));
    await tester.pump();

    final day = tester.widget<TextField>(find.byKey(AppKeys.birthGateDay));
    final month = tester.widget<TextField>(find.byKey(AppKeys.birthGateMonth));
    final year = tester.widget<TextField>(find.byKey(AppKeys.birthGateYear));
    expect(day.enabled, isFalse);
    expect(month.enabled, isFalse);
    expect(year.enabled, isFalse);
    expect(day.controller?.text, '30');
    expect(find.byKey(AppKeys.guardianName), findsOneWidget);

    await tester.enterText(find.byKey(AppKeys.birthGateDay), '1');
    await tester.pump();
    expect(day.controller?.text, '30');
    expect(find.byKey(AppKeys.guardianName), findsOneWidget);
  });

  testWidgets('portão sem data salva reage ao dia e ao mês', (tester) async {
    scapeUsesLiveBackend = true;
    final repo = FakeAuthRepository(
      signedIn: const CurrentUser(id: 'sem-data', displayName: 'Ana'),
    );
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
                onPressed: () => ensureAdultBirthDate(context, ref),
                child: const Text('abrir'),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open-gate')));
    await tester.pump();
    await tester.enterText(find.byKey(AppKeys.birthGateYear), '2008');
    await tester.pump();
    expect(find.byKey(AppKeys.guardianName), findsNothing);

    await tester.enterText(find.byKey(AppKeys.birthGateMonth), '12');
    await tester.enterText(find.byKey(AppKeys.birthGateDay), '30');
    await tester.pump();
    expect(find.byKey(AppKeys.guardianName), findsOneWidget);

    await tester.enterText(find.byKey(AppKeys.birthGateDay), '29');
    await tester.pump();
    expect(find.byKey(AppKeys.guardianName), findsNothing);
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
      GoRoute(
        path: '/cadastro',
        builder: (context, state) => const SignupScreen(),
      ),
      GoRoute(
        path: '/legal/:document',
        builder: (context, state) => const SizedBox.shrink(),
      ),
      GoRoute(path: '/', builder: (context, state) => const Text('home-ok')),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: noAutomaticRetry,
      overrides: [
        clockProvider.overrideWithValue(FixedClock(now)),
        authRepositoryProvider.overrideWithValue(
          FakeAuthRepository(signedIn: null),
        ),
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
      GoRoute(
        path: '/legal/:document',
        builder: (context, state) => const SizedBox.shrink(),
      ),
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
