import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/scape_logo.dart';
import 'package:scapematch/features/auth/data/fake_auth_repository.dart';
import 'package:scapematch/features/home/domain/store_launch.dart';
import 'package:scapematch/features/home/presentation/store_launch_banner.dart';
import 'package:scapematch/providers/repositories.dart';

import 'support/pump_app.dart';

void main() {
  test('some no começo de 1º de fevereiro de 2027 sem ficha', () {
    final config = StoreLaunchConfig.standard;
    expect(config.announcesAt(DateTime(2027, 1, 31, 23, 59, 59)), isTrue);
    expect(config.isVisible(DateTime(2027, 2, 1)), isFalse);
    expect(config.linksAt(DateTime(2027, 2, 1)), isFalse);
    expect(config.googlePlayUrl, isNull);
    expect(config.appStoreUrl, isNull);
  });

  test('com URL, o dia do lançamento troca o aviso por link', () {
    final config = StoreLaunchConfig(
      liveOn: DateTime(2027, 2, 1),
      googlePlayUrl:
          'https://play.google.com/store/apps/details?id=br.escapematch',
      appStoreUrl: ' https://apps.apple.com/app/id1 ',
    );
    final before = DateTime(2027, 1, 31);
    final launch = DateTime(2027, 2, 1);
    expect(config.announcesAt(before), isTrue);
    expect(config.linksAt(before), isFalse);
    expect(config.linksAt(launch), isTrue);
    expect(config.urlForGoogle(), contains('play.google.com'));
    expect(config.urlForApple(), contains('apps.apple.com'));
  });

  testWidgets('a Home logada mostra o aviso sem link', (tester) async {
    await pumpScapeMatch(tester);
    expect(find.text(StoreLaunchConfig.announceHeadline), findsOneWidget);
    expect(find.textContaining('Até lá, jogue pela web.'), findsOneWidget);
    expect(find.textContaining('Em breve'), findsOneWidget);
    expect(_linksInsideBanner(), findsNothing);
  });

  testWidgets('a Home de quem não entrou também mostra o aviso', (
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
    expect(find.text(StoreLaunchConfig.announceHeadline), findsOneWidget);
    expect(_linksInsideBanner(), findsNothing);
  });

  testWidgets('a faixa some em 1º de fevereiro de 2027', (tester) async {
    await pumpScapeMatch(
      tester,
      overrides: [
        clockProvider.overrideWithValue(FixedClock(DateTime(2027, 2, 1))),
      ],
    );
    expect(find.byKey(AppKeys.storeLaunchBanner), findsNothing);
    expect(find.text(StoreLaunchConfig.announceHeadline), findsNothing);
    expect(find.text('Demonstração'), findsOneWidget);
  });

  testWidgets('no dia do lançamento os selos com URL viram link', (
    tester,
  ) async {
    await pumpScapeMatch(
      tester,
      overrides: [
        clockProvider.overrideWithValue(FixedClock(DateTime(2027, 2, 1, 9))),
        storeLaunchConfigProvider.overrideWithValue(
          StoreLaunchConfig(
            liveOn: DateTime(2027, 2, 1),
            googlePlayUrl:
                'https://play.google.com/store/apps/details?id=br.escapematch',
            appStoreUrl: 'https://apps.apple.com/app/escapematch/id1',
          ),
        ),
      ],
    );
    expect(find.text(StoreLaunchConfig.liveHeadline), findsOneWidget);
    expect(find.textContaining('Em breve'), findsNothing);
    expect(_linksInsideBanner(), findsNWidgets(2));
  });

  testWidgets('o texto da faixa passa no contraste', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildAppTheme(Brightness.light),
          home: const Scaffold(body: StoreLaunchBanner(embedDemoChip: false)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    expect(
      tester.getSemantics(find.bySemanticsLabel('Google Play, em breve')),
      isNotNull,
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('App Store, em breve')),
      isNotNull,
    );
  });

  testWidgets('no celular o cartão das lojas fica separado do cabeçalho', (
    tester,
  ) async {
    await _expectLaunchSeparated(
      tester,
      size: const Size(390, 844),
      desktop: false,
    );
  });

  testWidgets('no site o cartão das lojas fica separado do cabeçalho', (
    tester,
  ) async {
    await _expectLaunchSeparated(
      tester,
      size: const Size(1280, 720),
      desktop: true,
    );
  });
}

Future<void> _expectLaunchSeparated(
  WidgetTester tester, {
  required Size size,
  required bool desktop,
}) async {
  await pumpScapeMatch(tester, viewport: size);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  await tester.pumpAndSettle();

  expect(tester.takeException(), isNull, reason: '$size');

  final banner = tester.getRect(find.byKey(AppKeys.storeLaunchBanner));
  final headerTops = <double>[
    tester.getTopLeft(find.byKey(AppKeys.citySelector)).dy,
    tester.getTopLeft(find.byKey(AppKeys.gameTypeSelector)).dy,
    tester.getTopLeft(find.byKey(AppKeys.groupSearch)).dy,
    tester.getTopLeft(find.byKey(AppKeys.createGroup)).dy,
  ];
  if (!desktop) {
    headerTops.add(
      tester
          .getTopLeft(
            find.byWidgetPredicate(
              (widget) =>
                  widget is ScapeLogo &&
                  widget.variant == ScapeLogoVariant.mark &&
                  widget.height == 28,
            ),
          )
          .dy,
    );
  }
  final headerTop = headerTops.reduce((a, b) => a < b ? a : b);
  expect(
    headerTop - banner.bottom,
    greaterThanOrEqualTo(StoreLaunchBanner.headerGap),
    reason: '$size banner=$banner headerTop=$headerTop',
  );
  expect(banner.left, greaterThanOrEqualTo(StoreLaunchBanner.inset - 0.5));
  expect(
    banner.right,
    lessThanOrEqualTo(size.width - StoreLaunchBanner.inset + 0.5),
  );
  expect(banner.bottom, lessThan(headerTop));
  expect(
    tester.getTopLeft(find.byKey(AppKeys.groupSearch)).dy,
    greaterThan(banner.bottom),
  );
  expect(
    tester.getTopLeft(find.byKey(AppKeys.createGroup)).dy,
    greaterThan(banner.bottom),
  );
}

Finder _linksInsideBanner() {
  return find.descendant(
    of: find.byKey(AppKeys.storeLaunchBanner),
    matching: find.byType(InkWell),
  );
}
