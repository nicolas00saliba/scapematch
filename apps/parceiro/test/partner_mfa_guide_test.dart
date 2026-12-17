import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch_parceiro/features/partner/data/pagbank_signup_repository.dart';
import 'package:scapematch_parceiro/features/partner/data/partner_account_mfa.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_authenticator_guide.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_reauth_dialog.dart';
import 'package:scapematch_parceiro/features/partner/presentation/venue_pagbank_signup_card.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

void main() {
  test('os pares de texto do guia passam de 4,5:1', () {
    expect(
      authenticatorGuideContrast(
        const Color(0xFF000000),
        const Color(0xFFFFFFFF),
      ),
      closeTo(21, 0.05),
    );
    for (final pair in authenticatorGuideTextPairs) {
      expect(
        authenticatorGuideContrast(pair.$1, pair.$2),
        greaterThanOrEqualTo(4.5),
        reason: '${pair.$1} sobre ${pair.$2}',
      );
    }
  });

  test('a chave antiga continua válida e a URI não é obrigatória', () {
    const legacy = PartnerTotpEnrollment(factorId: 'fator', secret: 'ABC234');
    expect(legacy.qrCode, isNull);
    expect(legacy.uri, isNull);
    expect(legacy.setupUri, startsWith('otpauth://totp/'));
    expect(legacy.setupUri, contains('secret=ABC234'));
    expect(legacy.setupUri, contains('issuer=EscapeMatch'));
    expect(legacy.setupUri, contains('digits=6'));
    expect(legacy.setupUri, contains('period=30'));

    const given = PartnerTotpEnrollment(
      factorId: 'fator',
      secret: 'ABC234',
      uri: 'otpauth://totp/Casa?secret=ABC234',
    );
    expect(given.setupUri, 'otpauth://totp/Casa?secret=ABC234');
  });

  test('o SVG do cadastro só entra quando é SVG de verdade', () {
    const svg =
        '<svg xmlns="http://www.w3.org/2000/svg" width="8" height="8">'
        '<rect width="8" height="8" fill="white"/></svg>';
    expect(
      svgMarkupFromTotpQr('data:image/svg+xml;utf-8,$svg'),
      contains('<svg'),
    );
    expect(svgMarkupFromTotpQr(svg), contains('<svg'));
    expect(svgMarkupFromTotpQr('nao-e-svg'), isNull);
    expect(svgMarkupFromTotpQr(''), isNull);
  });

  testWidgets('o guia cabe no celular, copia a chave e confirma o código', (
    tester,
  ) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => null,
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    });
    final opened = <Uri>[];
    final mfa = MemoryPartnerAccountMfa(enrolled: false);
    await _pump(tester, size: const Size(390, 844), mfa: mfa, opened: opened);
    await _openEnrollment(tester);
    expect(tester.takeException(), isNull);

    expect(find.text(PartnerMessages.pagbankMfaEnrollIntro), findsOneWidget);
    expect(find.text(PartnerMessages.pagbankMfaAppGoogle), findsOneWidget);
    expect(find.text(PartnerMessages.pagbankMfaAppMicrosoft), findsOneWidget);
    expect(find.text(PartnerMessages.pagbankMfaAppAuthy), findsOneWidget);
    expect(find.text(PartnerMessages.pagbankMfaAppGoogleLine), findsOneWidget);
    expect(find.text(PartnerMessages.pagbankMfaStepApps), findsOneWidget);
    expect(find.text(PartnerMessages.pagbankMfaStepAdd), findsOneWidget);
    expect(find.text(PartnerMessages.pagbankMfaStepCode), findsOneWidget);
    expect(find.text(PartnerMessages.pagbankMfaGuidePlus), findsOneWidget);
    expect(find.text(PartnerMessages.pagbankMfaGuideManual), findsOneWidget);
    expect(find.text(PartnerMessages.pagbankMfaGuideSave), findsOneWidget);
    expect(find.text('EscapeMatch · 482 910'), findsOneWidget);
    expect(
      find.text(PartnerMessages.pagbankMfaCodeSampleCaption),
      findsOneWidget,
    );
    expect(find.text('Google Play'), findsNWidgets(3));
    expect(find.text('App Store'), findsNWidgets(3));

    final field = tester.widget<TextField>(
      find.byKey(PartnerKeys.withdrawalTotp),
    );
    expect(field.keyboardType, TextInputType.number);
    expect(field.decoration?.hintText, '000000');

    await tester.ensureVisible(find.byKey(PartnerKeys.pagbankMfaCopySecret));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(PartnerKeys.pagbankMfaCopySecret));
    await tester.pumpAndSettle();
    expect(find.text(PartnerMessages.pagbankMfaSecretCopied), findsOneWidget);
    expect(tester.takeException(), isNull);

    const launchChannels = [
      'plugins.flutter.io/url_launcher',
      'dev.flutter.pigeon.url_launcher_linux.UrlLauncherApi.launchUrl',
    ];
    for (final name in launchChannels) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel(name),
        (call) async => throw PlatformException(code: 'launch'),
      );
    }
    addTearDown(() {
      for (final name in launchChannels) {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          MethodChannel(name),
          null,
        );
      }
    });
    final store = find.descendant(
      of: find.byKey(PartnerKeys.pagbankMfaEnroll),
      matching: find.widgetWithText(
        OutlinedButton,
        PartnerMessages.pagbankMfaPlay,
      ),
    );
    await tester.ensureVisible(store.first);
    await tester.tap(store.first);
    await tester.pumpAndSettle();
    expect(find.text(PartnerMessages.pagbankMfaStoreFailed), findsOneWidget);

    await tester.ensureVisible(find.text(PartnerMessages.pagbankMfaScanQr));
    await tester.tap(find.text(PartnerMessages.pagbankMfaScanQr));
    await tester.pumpAndSettle();
    expect(find.text(PartnerMessages.pagbankMfaScanQrHelp), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.byKey(PartnerKeys.withdrawalTotp));
    await tester.enterText(find.byKey(PartnerKeys.withdrawalTotp), '123456');
    await tester.tap(find.byKey(PartnerKeys.withdrawalConfirm));
    await tester.pumpAndSettle();
    expect(mfa.enrolled, isTrue);
    expect(mfa.notices, 1);
    expect(opened, isNotEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no desktop o QR aparece junto da chave, sem estourar', (
    tester,
  ) async {
    await _pump(tester, size: const Size(1280, 960));
    await _openEnrollment(tester);
    expect(tester.takeException(), isNull);
    expect(find.text(PartnerMessages.pagbankMfaScanQrHelp), findsOneWidget);
    expect(find.text('Ocultar QR Code'), findsNothing);
    expect(find.byKey(PartnerKeys.pagbankMfaSecret), findsOneWidget);
    expect(find.byKey(PartnerKeys.withdrawalConfirm), findsOneWidget);
  });

  testWidgets('SVG do servidor vira a imagem do QR', (tester) async {
    const svg =
        '<svg xmlns="http://www.w3.org/2000/svg" width="12" height="12">'
        '<rect width="12" height="12" fill="#ffffff"/></svg>';
    final code = TextEditingController();
    addTearDown(code.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Brightness.light),
        home: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(
              width: 800,
              child: PartnerAuthenticatorGuide(
                enrollment: const PartnerTotpEnrollment(
                  factorId: 'fator',
                  secret: 'TESTSECRETO',
                  qrCode: svg,
                ),
                code: code,
                onCopySecret: () {},
                copyNotice: null,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SvgPicture), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('quem já cadastrou vê de onde vem o código', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Brightness.light),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () {
                showDialog<void>(
                  context: context,
                  builder: (context) => PartnerReauthDialog(
                    needsTotp: true,
                    onSubmit: (_, _) async => null,
                  ),
                );
              },
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.text(PartnerMessages.pagbankMfaCodeHelp), findsOneWidget);
    expect(find.byKey(PartnerKeys.withdrawalTotp), findsOneWidget);
    expect(find.byKey(PartnerKeys.withdrawalPassword), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('conta Google já com autenticador também explica o código', (
    tester,
  ) async {
    final mfa = MemoryPartnerAccountMfa(
      enrolled: true,
      googleOnlyAccount: true,
    );
    await _pump(tester, size: const Size(500, 1400), mfa: mfa);
    await tester.tap(find.byKey(PartnerKeys.pagbankHaveAccount));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(PartnerKeys.pagbankSignupConnect));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(PartnerKeys.pagbankMfaGoogle));
    await tester.pumpAndSettle();
    expect(find.text(PartnerMessages.pagbankMfaCodeHelp), findsOneWidget);
    expect(find.byKey(PartnerKeys.withdrawalTotp), findsOneWidget);
    expect(find.byKey(PartnerKeys.withdrawalPassword), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('prints do guia no celular e no desktop', (tester) async {
    await _loadFonts();
    final dir = Directory('/opt/cursor/artifacts');
    dir.createSync(recursive: true);

    await _pump(tester, size: const Size(390, 844));
    await _openEnrollment(tester);
    expect(tester.takeException(), isNull);
    await _shot(tester, '${dir.path}/mfa-guia-mobile-1.png');

    await tester.ensureVisible(find.byKey(PartnerKeys.withdrawalTotp));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await _shot(tester, '${dir.path}/mfa-guia-mobile-2.png');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await _pump(tester, size: const Size(1280, 960));
    await _openEnrollment(tester);
    expect(tester.takeException(), isNull);
    await _shot(tester, '${dir.path}/mfa-guia-desktop.png');
  });
}

Future<void> _pump(
  WidgetTester tester, {
  required Size size,
  PartnerAccountMfa? mfa,
  List<Uri>? opened,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        pagbankSignupRepositoryProvider.overrideWithValue(
          MemoryPagbankSignupRepository(),
        ),
        partnerAccountMfaProvider.overrideWithValue(
          mfa ?? MemoryPartnerAccountMfa(enrolled: false),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        home: Scaffold(
          body: ListView(
            children: [
              VenuePagbankSignupCard(
                venueId: 'casa',
                onOpen: opened?.add,
                receivesPayments: false,
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openEnrollment(WidgetTester tester) async {
  await tester.tap(find.byKey(PartnerKeys.pagbankHaveAccount));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(PartnerKeys.pagbankSignupConnect));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.byKey(PartnerKeys.withdrawalPassword),
    'senha-da-casa',
  );
  await tester.tap(find.byKey(PartnerKeys.pagbankMfaEnrollStart));
  await tester.pumpAndSettle();
  expect(find.text('TESTSECRETO'), findsOneWidget);
}

Future<void> _loadFonts() async {
  const dir = '/home/ubuntu/sdk/flutter/bin/cache/artifacts/material_fonts';
  if (!File('$dir/Roboto-Regular.ttf').existsSync()) return;
  Future<ByteData> bytes(String name) async {
    final data = File('$dir/$name').readAsBytesSync();
    return ByteData.view(data.buffer);
  }

  final roboto = FontLoader('Roboto')
    ..addFont(bytes('Roboto-Regular.ttf'))
    ..addFont(bytes('Roboto-Medium.ttf'))
    ..addFont(bytes('Roboto-Bold.ttf'));
  await roboto.load();
  final monoFile = File('/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf');
  if (!monoFile.existsSync()) return;
  final mono = FontLoader('monospace')
    ..addFont(Future.value(ByteData.view(monoFile.readAsBytesSync().buffer)));
  await mono.load();
}

Future<void> _shot(WidgetTester tester, String path) async {
  await tester.pump();
  final view = tester.binding.renderViews.first;
  // ignore: invalid_use_of_protected_member
  final layer = view.layer;
  expect(layer, isA<OffsetLayer>());
  final image = await tester.runAsync(
    () =>
        (layer! as OffsetLayer).toImage(Offset.zero & view.size, pixelRatio: 2),
  );
  if (image == null) throw StateError(path);
  final bytes = await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.png),
  );
  File(path).writeAsBytesSync(bytes!.buffer.asUint8List());
  image.dispose();
}
