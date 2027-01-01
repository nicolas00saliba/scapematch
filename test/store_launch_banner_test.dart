import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/features/auth/data/fake_auth_repository.dart';
import 'package:scapematch/providers/repositories.dart';

import 'support/pump_app.dart';

// Desde 31/12/2026 o EscapeMatch está na App Store. O anúncio de
// lançamento ("chega às lojas em 1º de fevereiro de 2027") saiu da Home.
void main() {
  test('o anúncio de lançamento nas lojas não existe mais no código', () {
    expect(
      File('lib/features/home/domain/store_launch.dart').existsSync(),
      isFalse,
    );
    expect(
      File('lib/features/home/presentation/store_launch_banner.dart')
          .existsSync(),
      isFalse,
    );
    final home = File('lib/features/home/presentation/home_screen.dart')
        .readAsStringSync();
    expect(home.contains('StoreLaunch'), isFalse);
  });

  testWidgets('a Home logada não mostra o anúncio de lançamento', (
    tester,
  ) async {
    await pumpScapeMatch(tester);
    _expectNoLaunchNotice();
    expect(find.text('Demonstração'), findsOneWidget);
  });

  testWidgets('a Home de quem não entrou também não mostra o anúncio', (
    tester,
  ) async {
    await pumpScapeMatch(
      tester,
      overrides: [
        authRepositoryProvider.overrideWithValue(
          FakeAuthRepository(signedIn: null),
        ),
      ],
    );
    _expectNoLaunchNotice();
  });

  testWidgets('no celular a Home começa pelo cabeçalho', (tester) async {
    await _expectHeaderAtTop(
      tester,
      size: const Size(390, 844),
      desktop: false,
    );
  });

  testWidgets(
    'no site a Home começa pelo cabeçalho, com o selo de demonstração',
    (tester) async {
      await _expectHeaderAtTop(
        tester,
        size: const Size(1280, 720),
        desktop: true,
      );
    },
  );
}

void _expectNoLaunchNotice() {
  expect(find.byKey(const Key('store-launch-banner')), findsNothing);
  expect(find.textContaining('chega à Google Play'), findsNothing);
  expect(find.textContaining('fevereiro de 2027'), findsNothing);
  expect(find.textContaining('Até lá, jogue pela web.'), findsNothing);
  expect(find.bySemanticsLabel('App Store, em breve'), findsNothing);
  expect(find.bySemanticsLabel('Google Play, em breve'), findsNothing);
}

Future<void> _expectHeaderAtTop(
  WidgetTester tester, {
  required Size size,
  required bool desktop,
}) async {
  await pumpScapeMatch(tester, viewport: size);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  await tester.pumpAndSettle();

  expect(tester.takeException(), isNull, reason: '$size');
  _expectNoLaunchNotice();
  if (desktop) {
    expect(find.text('Demonstração'), findsOneWidget);
  }
}
