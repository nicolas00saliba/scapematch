import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch_parceiro/features/partner/data/pagbank_signup_repository.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/venue_pagbank_signup_card.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

import 'enter_partner_mfa.dart';

void main() {
  testWidgets('salva conectado, confirmação e desconectado', (tester) async {
    if (Platform.environment['SCAPEMATCH_PARTNER_SHOTS'] != '1') return;
    final dir = Directory('/opt/cursor/artifacts')..createSync(recursive: true);
    await tester.runAsync(_loadFonts);

    const size = Size(390, 980);
    final server = MemoryPagbankServer()
      ..link(
        accountId: 'ACCO_F74B8490-77C0-4F9C-88EA-E98735B413CA',
        houseName: 'Ninja Escape Room',
      );
    final repo = MemoryPagbankSignupRepository(server: server);
    await _pump(tester, repo, size);
    expect(find.byKey(PartnerKeys.pagbankAccountSwap), findsOneWidget);
    await _shot(tester, dir, 'pagbank-conectado.png', size);

    await tester.tap(find.byKey(PartnerKeys.pagbankAccountSwap));
    await tester.pumpAndSettle();
    expect(find.text(PartnerMessages.pagbankSwapTitle), findsOneWidget);
    await _shot(tester, dir, 'pagbank-desconectar-dialogo.png', size);

    await tester.tap(find.byKey(PartnerKeys.pagbankAccountSwapConfirm));
    await enterPartnerMfa(tester);
    expect(find.byKey(PartnerKeys.pagbankSignupConnect), findsOneWidget);
    expect(server.account.connected, isFalse);
    await _shot(tester, dir, 'pagbank-desconectado.png', size);
  });
}

Future<void> _pump(
  WidgetTester tester,
  MemoryPagbankSignupRepository repo,
  Size size,
) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [pagbankSignupRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
            children: [
              VenuePagbankSignupCard(
                venueId: 'casa',
                onOpen: (_) {},
                receivesPayments: true,
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _shot(
  WidgetTester tester,
  Directory dir,
  String name,
  Size expected,
) async {
  await tester.pump();
  final view = tester.binding.renderViews.first;
  // ignore: invalid_use_of_protected_member
  final layer = view.layer;
  expect(layer, isA<OffsetLayer>(), reason: name);
  final image = await tester.runAsync(
    () =>
        (layer! as OffsetLayer).toImage(Offset.zero & view.size, pixelRatio: 2),
  );
  expect(image!.width, (expected.width * 2).round(), reason: name);
  final bytes = await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.png),
  );
  File('${dir.path}/$name').writeAsBytesSync(bytes!.buffer.asUint8List());
  image.dispose();
}

Future<void> _loadFonts() async {
  const dir = '/home/ubuntu/flutter/bin/cache/artifacts/material_fonts';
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
