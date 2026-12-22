import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/retry.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/data/fake_database.dart';
import 'package:scapematch/core/data/sample_data.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/auth/data/fake_auth_repository.dart';
import 'package:scapematch/features/auth/presentation/google_sign_in_button.dart';
import 'package:scapematch/features/auth/presentation/login_screen.dart';
import 'package:scapematch/features/auth/presentation/signup_screen.dart';
import 'package:scapematch/features/cities/data/fake_city_repository.dart';
import 'package:scapematch/providers/repositories.dart';

void main() {
  testWidgets('iOS nativo esconde Continuar com Google no login e no cadastro', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      expect(googleSignInVisible, isFalse);

      final auth = FakeAuthRepository(signedIn: null);
      final database = buildSampleDatabase(now: DateTime(2026, 11, 4, 15));

      await _pump(tester, database, auth, const LoginScreen());
      expect(find.byKey(AppKeys.googleSignIn), findsNothing);
      expect(find.text('Continuar com Google'), findsNothing);
      expect(find.text('ou'), findsNothing);
      expect(find.byKey(AppKeys.loginEmail), findsOneWidget);
      expect(find.byKey(AppKeys.forgotPassword), findsOneWidget);
      expect(find.text('Esqueci a senha'), findsOneWidget);

      await _pump(tester, database, auth, const SignupScreen());
      expect(find.byKey(AppKeys.googleSignIn), findsNothing);
      expect(find.text('Continuar com Google'), findsNothing);
      expect(find.byKey(AppKeys.signupName), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('Android continua mostrando Continuar com Google', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      expect(googleSignInVisible, isTrue);

      final auth = FakeAuthRepository(signedIn: null);
      final database = buildSampleDatabase(now: DateTime(2026, 11, 4, 15));
      await _pump(tester, database, auth, const LoginScreen());
      expect(find.byKey(AppKeys.googleSignIn), findsOneWidget);
      expect(find.text('Continuar com Google'), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

Future<void> _pump(
  WidgetTester tester,
  FakeDatabase database,
  FakeAuthRepository auth,
  Widget home,
) async {
  tester.view.physicalSize = const Size(390, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      retry: noAutomaticRetry,
      overrides: [
        clockProvider.overrideWithValue(FixedClock(DateTime(2026, 11, 4, 15))),
        cityRepositoryProvider.overrideWithValue(
          FakeCityRepository(database, latency: Duration.zero),
        ),
        authRepositoryProvider.overrideWithValue(auth),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        locale: const Locale('pt', 'BR'),
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
}
