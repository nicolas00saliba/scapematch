import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/features/auth/data/fake_auth_repository.dart';
import 'package:scapematch/features/auth/presentation/auth_return.dart';
import 'package:scapematch/features/referral/data/house_referral_repository.dart';
import 'package:scapematch/features/referral/domain/house_referral.dart';
import 'package:scapematch/providers/repositories.dart';

import 'support/pump_app.dart';
import 'support/sample_clock.dart';

void main() {
  test('o login pode voltar para a página de indicação com o código', () {
    expect(
      afterAuthLocation('/indicar?codigo=CASA7F3A'),
      '/indicar?codigo=CASA7F3A',
    );
  });

  testWidgets('quem não tem conta vê o cadastro por e-mail', (tester) async {
    if (Platform.environment['SCAPEMATCH_INDICACAO_SHOTS'] == '1') {
      await _loadFonts();
    }
    await pumpScapeMatch(
      tester,
      viewport: const Size(390, 844),
      overrides: [
        clockProvider.overrideWithValue(FixedClock(sampleNow)),
        authRepositoryProvider.overrideWithValue(
          FakeAuthRepository(signedIn: null),
        ),
      ],
    );
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/indicar');
    await tester.pumpAndSettle();
    expect(find.text('Nome'), findsOneWidget);
    expect(find.text('E-mail'), findsOneWidget);
    expect(find.text(referHouseIntro), findsOneWidget);
    expect(find.textContaining('12 meses'), findsOneWidget);
    expect(find.textContaining('parte da EscapeMatch'), findsOneWidget);
    expect(find.textContaining('própria casa'), findsOneWidget);
    expect(find.textContaining('uma vez'), findsOneWidget);
    if (Platform.environment['SCAPEMATCH_INDICACAO_SHOTS'] == '1') {
      await tester.pumpAndSettle();
      await _shot(
        tester,
        Directory('/opt/cursor/artifacts'),
        'indicacao-sem-login-390.png',
      );
    }
  });

  testWidgets('receber o código envia o e-mail', (tester) async {
    final auth = FakeAuthRepository(signedIn: null);
    await pumpScapeMatch(
      tester,
      viewport: const Size(390, 844),
      overrides: [
        clockProvider.overrideWithValue(FixedClock(sampleNow)),
        authRepositoryProvider.overrideWithValue(auth),
      ],
    );
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/indicar');
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('refer-name')), 'Ana');
    await tester.enterText(
      find.byKey(const Key('refer-email')),
      'ana@example.com',
    );
    await tester.tap(find.byKey(const Key('refer-submit')));
    await tester.pumpAndSettle();
    expect(auth.referralCodeEmails, ['ana@example.com']);
    expect(find.text('Confira seu e-mail'), findsOneWidget);
  });

  testWidgets('quem já entrou vê o código e a parte acumulada', (tester) async {
    if (Platform.environment['SCAPEMATCH_INDICACAO_SHOTS'] == '1') {
      await _loadFonts();
    }
    await pumpScapeMatch(
      tester,
      viewport: const Size(390, 844),
      overrides: [clockProvider.overrideWithValue(FixedClock(sampleNow))],
    );
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/indicar');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('refer-panel')), findsOneWidget);
    expect(find.text('Código CASA7F3A'), findsOneWidget);
    expect(find.text('Escape 60 · Aguardando a casa'), findsOneWidget);
    expect(find.text(referPayoutPoints), findsOneWidget);
    expect(find.text(referPayoutPix), findsOneWidget);
    if (Platform.environment['SCAPEMATCH_INDICACAO_SHOTS'] == '1') {
      await _shot(
        tester,
        Directory('/opt/cursor/artifacts'),
        'indicacao-logado-390.png',
      );
      await tester.tap(find.text(referPayoutPoints));
      await tester.pumpAndSettle();
      await _shot(
        tester,
        Directory('/opt/cursor/artifacts'),
        'indicacao-pontos-390.png',
      );
      await tester.tap(find.text(referPayoutPix));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('refer-pix-key')),
        'ana@example.com',
      );
      await tester.pumpAndSettle();
      await _shot(
        tester,
        Directory('/opt/cursor/artifacts'),
        'indicacao-pix-390.png',
      );
    }
  });

  testWidgets('quem já entrou e não tem código recebe um', (tester) async {
    final referral = FakeHouseReferralRepository(empty: true);
    await pumpScapeMatch(
      tester,
      viewport: const Size(390, 844),
      overrides: [
        clockProvider.overrideWithValue(FixedClock(sampleNow)),
        houseReferralRepositoryProvider.overrideWithValue(referral),
      ],
    );
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/indicar');
    await tester.pumpAndSettle();
    expect(referral.ensureCalls, 1);
    expect(find.text('Código CASA7F3A'), findsOneWidget);
  });

  testWidgets('chave Pix inválida não segue para o pedido', (tester) async {
    final referral = FakeHouseReferralRepository();
    await pumpScapeMatch(
      tester,
      viewport: const Size(390, 844),
      overrides: [
        clockProvider.overrideWithValue(FixedClock(sampleNow)),
        houseReferralRepositoryProvider.overrideWithValue(referral),
      ],
    );
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/indicar');
    await tester.pumpAndSettle();
    await tester.tap(find.text(referPayoutPix));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('refer-pix-key')), 'abc');
    await tester.tap(find.byKey(const Key('refer-pix-save')));
    await tester.pumpAndSettle();
    expect(find.text(referPixInvalid), findsOneWidget);
    expect(referral.pixCalls, 0);
    await tester.enterText(
      find.byKey(const Key('refer-pix-key')),
      'ana@example.com',
    );
    await tester.tap(find.byKey(const Key('refer-pix-save')));
    await tester.pumpAndSettle();
    expect(referral.pixCalls, 1);
  });

  testWidgets('a ficha não parceira oferece a indicação', (tester) async {
    await pumpScapeMatch(
      tester,
      viewport: const Size(390, 844),
      overrides: [clockProvider.overrideWithValue(FixedClock(sampleNow))],
    );
    GoRouter.of(tester.element(find.byType(Scaffold).first))
        .go('/catalogo/cat-escape-60-cwb');
    await tester.pumpAndSettle();
    expect(find.text(referHouseLinkLabel), findsOneWidget);
    await tester.tap(find.byKey(const Key('unclaimed-refer')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('refer-panel')), findsOneWidget);
  });
}

Future<void> _loadFonts() async {
  const dir = '/home/ubuntu/sdk/flutter/bin/cache/artifacts/material_fonts';
  if (!File('$dir/Roboto-Regular.ttf').existsSync()) return;
  Future<ByteData> bytes(String name) async {
    final data = File('$dir/$name').readAsBytesSync();
    return ByteData.view(Uint8List.fromList(data).buffer);
  }

  final roboto = FontLoader('Roboto')
    ..addFont(bytes('Roboto-Regular.ttf'))
    ..addFont(bytes('Roboto-Medium.ttf'))
    ..addFont(bytes('Roboto-Bold.ttf'));
  final icons = FontLoader('MaterialIcons')
    ..addFont(bytes('MaterialIcons-Regular.otf'));
  await roboto.load();
  await icons.load();
}

Future<void> _shot(WidgetTester tester, Directory dir, String name) async {
  dir.createSync(recursive: true);
  await tester.pump();
  final view = tester.binding.renderViews.first;
  // ignore: invalid_use_of_protected_member
  final layer = view.layer;
  final image = await tester.runAsync(
    () =>
        (layer! as OffsetLayer).toImage(Offset.zero & view.size, pixelRatio: 1),
  );
  final bytes = await tester.runAsync(
    () => image!.toByteData(format: ui.ImageByteFormat.png),
  );
  File('${dir.path}/$name').writeAsBytesSync(bytes!.buffer.asUint8List());
  image!.dispose();
}
