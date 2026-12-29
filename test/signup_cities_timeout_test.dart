import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/retry.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/features/auth/data/fake_auth_repository.dart';
import 'package:scapematch/features/auth/presentation/signup_screen.dart';
import 'package:scapematch/features/cities/data/city_repository.dart';
import 'package:scapematch/features/cities/domain/city.dart';
import 'package:scapematch/providers/repositories.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  testWidgets(
    '504 no carregamento inicial das cidades mostra aviso e tenta de novo',
    (tester) async {
      final previous = scapeUsesLiveBackend;
      scapeUsesLiveBackend = true;
      addTearDown(() => scapeUsesLiveBackend = previous);

      final cities = _FlakyCityRepository(
        failures: 2,
        error: const PostgrestException(
          message: '',
          code: '504',
          details: 'Gateway Timeout',
        ),
      );

      await _pumpSignup(tester, cities);
      await tester.pump();
      expect(tester.takeException(), isNull);

      await tester.pump(const Duration(milliseconds: 50));
      expect(
        find.text(
          'Não foi possível carregar as cidades agora. Tente de novo.',
        ),
        findsOneWidget,
      );

      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(cities.calls, 3);
      expect(
        find.text(
          'Não foi possível carregar as cidades agora. Tente de novo.',
        ),
        findsNothing,
      );
    },
  );

  testWidgets(
    'timeout persistente esgota as tentativas e mantém o aviso em português',
    (tester) async {
      final previous = scapeUsesLiveBackend;
      scapeUsesLiveBackend = true;
      addTearDown(() => scapeUsesLiveBackend = previous);

      final cities = _FlakyCityRepository(
        failures: 20,
        error: const PostgrestException(
          message: '',
          code: '504',
          details: 'Gateway Timeout',
        ),
      );

      await _pumpSignup(tester, cities);
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(cities.calls, lessThanOrEqualTo(3));
      expect(cities.calls, greaterThanOrEqualTo(1));
      expect(
        find.text(
          'Não foi possível carregar as cidades agora. Tente de novo.',
        ),
        findsOneWidget,
      );
      expect(find.text('Criar conta'), findsOneWidget);
    },
  );
}

Future<void> _pumpSignup(
  WidgetTester tester,
  CityRepository cities,
) async {
  tester.view.physicalSize = const Size(390, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      retry: noAutomaticRetry,
      overrides: [
        cityRepositoryProvider.overrideWithValue(cities),
        authRepositoryProvider.overrideWithValue(
          FakeAuthRepository(signedIn: null),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        locale: const Locale('pt', 'BR'),
        supportedLocales: const [Locale('pt', 'BR')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const SignupScreen(),
      ),
    ),
  );
}

class _FlakyCityRepository implements CityRepository {
  _FlakyCityRepository({required this.failures, required this.error});

  final int failures;
  final Object error;
  var calls = 0;

  @override
  Future<List<City>> listCities() async {
    calls += 1;
    if (calls <= failures) {
      throw error;
    }
    return knownCities;
  }
}
