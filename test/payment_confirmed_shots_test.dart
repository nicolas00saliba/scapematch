import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/retry.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/mode/app_mode.dart';
import 'package:scapematch/features/groups/presentation/pay_share_sheet.dart';
import 'package:scapematch/features/payments/domain/payment_method.dart';
import 'package:scapematch/features/wallet/presentation/wallet_providers.dart';
import 'package:scapematch/providers/repositories.dart';

const _pix =
    '00020126580014BR.GOV.BCB.PIX0136pagbank.real.payload520400005303986540590.00';

/// Gera os prints do aviso de pagamento em 390 px.
/// `SCAPEMATCH_PAYMENT_SHOTS=<pasta>` liga o teste. Sem isso ele não faz nada.
void main() {
  testWidgets('prints do aviso de pagamento confirmado', (tester) async {
    final out = Platform.environment['SCAPEMATCH_PAYMENT_SHOTS'];
    if (out == null || out.isEmpty) return;
    final dir = Directory(out)..createSync(recursive: true);
    await tester.runAsync(_loadFonts);
    for (final dark in [false, true]) {
      final tag = dark ? 'escuro' : 'claro';
      await _scenario(tester, dir, dark, '$tag-1-pix-esperando', pix: true);
      await _scenario(tester, dir, dark, '$tag-2-pix-confirmado',
          pix: true, paidLater: true);
      await _scenario(tester, dir, dark, '$tag-3-cartao-pago', paid: true);
      await _scenario(tester, dir, dark, '$tag-4-cartao-reservado');
    }
  });
}

Future<void> _scenario(
  WidgetTester tester,
  Directory dir,
  bool dark,
  String name, {
  bool pix = false,
  bool paidLater = false,
  bool paid = false,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  var settled = false;
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(
    ProviderScope(
      retry: noAutomaticRetry,
      overrides: [
        backendPlanProvider.overrideWithValue(planFor(AppMode.real)),
        paymentMethodsProvider.overrideWith(
          (ref) async => [
            PaymentMethod(
              id: 'card-real',
              brand: CardBrand.visa,
              last4: '1111',
              nickname: 'Pessoal',
            ),
          ],
        ),
      ],
      child: MaterialApp(
        theme: buildAppTheme(dark ? Brightness.dark : Brightness.light),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPayShareSheet(
                context: context,
                amountCents: 9000,
                reference: 'g',
                roomName: 'Sala Iluminati',
                houseName: 'Casa Mistério',
                startsAt: DateTime(2026, 12, 12, 19, 30),
                isShareSettled: pix ? () async => settled : null,
                pixCheckInterval: const Duration(seconds: 1),
                onPay: (kind, {savedCardId, installments = 1, expectedAmountCents}) async {
                  if (kind == PaymentMethodKind.pix) {
                    return const ShareChargeView(pixCode: _pix);
                  }
                  return ShareChargeView(
                    outcome: paid ? PaySheetOutcome.paid : PaySheetOutcome.reserved,
                  );
                },
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  if (!pix) {
    await tester.tap(find.byKey(const Key('pay-method-card')));
    await tester.pumpAndSettle();
  }
  await tester.scrollUntilVisible(
    find.byKey(const Key('pay-charge')),
    200,
    scrollable: find
        .descendant(
          of: find.byKey(const Key('pay-sheet')),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.tap(find.byKey(const Key('pay-charge')));
  await tester.pumpAndSettle();
  if (paidLater) {
    settled = true;
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 150));
    await _shot(tester, dir, '$name-meio-da-animacao.png');
    await tester.pumpAndSettle();
  }
  await _shot(tester, dir, '$name.png');
  tester.view.resetPhysicalSize;
  tester.view.resetDevicePixelRatio;
}

Future<void> _shot(WidgetTester tester, Directory dir, String name) async {
  await tester.pump();
  final view = tester.binding.renderViews.first;
  // ignore: invalid_use_of_protected_member
  final layer = view.layer! as OffsetLayer;
  final image = await tester.runAsync(
    () => layer.toImage(Offset.zero & view.size, pixelRatio: 1),
  );
  final bytes = await tester.runAsync(
    () => image!.toByteData(format: ui.ImageByteFormat.png),
  );
  File('${dir.path}/$name').writeAsBytesSync(bytes!.buffer.asUint8List());
  image!.dispose();
}

Future<void> _loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'] ?? '';
  final dir = '$root/bin/cache/artifacts/material_fonts';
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
