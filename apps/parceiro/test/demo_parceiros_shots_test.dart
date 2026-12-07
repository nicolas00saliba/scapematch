import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_account.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/venue_referral_code.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

import 'support/pump_parceiro.dart';

void main() {
  testWidgets('salva a casa e as salas da Ninja no Parceiro', (tester) async {
    if (Platform.environment['SCAPEMATCH_DEMO_SHOTS'] != '1') {
      return;
    }
    final dir = Directory('/opt/cursor/artifacts')..createSync(recursive: true);
    await tester.runAsync(_loadFonts);
    const size = Size(412, 915);
    await pumpParceiro(tester, size: size);
    await tester.enterText(
      find.byKey(PartnerKeys.partnerEmail),
      partnerDemoAccount.email,
    );
    await tester.enterText(
      find.byKey(PartnerKeys.partnerPassword),
      partnerDemoPassword,
    );
    await tester.tap(find.byKey(PartnerKeys.partnerSubmit));
    await tester.pumpAndSettle();
    expect(find.text('Ninja Escape Room'), findsWidgets);
    expect(
      find.text('Compartilhe: $demoVenueReferralCode'),
      findsOneWidget,
    );
    expect(find.textContaining('CASADEMO'), findsNothing);
    await _shot(tester, dir, 'parceiro-casa.png', size);

    final rooms = find.widgetWithText(ChoiceChip, PartnerMessages.rooms);
    await tester.scrollUntilVisible(
      rooms,
      240,
      scrollable: find.byWidgetPredicate(
        (widget) => widget is Scrollable && widget.axis == Axis.horizontal,
      ),
    );
    await tester.tap(rooms);
    await tester.pumpAndSettle();
    expect(find.text(PartnerMessages.roomsTitle), findsOneWidget);
    final photo = find.byWidgetPredicate(
      (widget) =>
          widget is Image && widget.semanticLabel == 'Foto de Missão Ninja',
    );
    await tester.scrollUntilVisible(
      photo,
      300,
      scrollable: find.byWidgetPredicate(
        (widget) => widget is Scrollable && widget.axis == Axis.vertical,
      ),
    );
    expect(find.text('Missão Ninja'), findsWidgets);
    final context = tester.element(photo);
    await tester.runAsync(
      () => precacheImage(tester.widget<Image>(photo).image, context),
    );
    await tester.pumpAndSettle();
    await _shot(tester, dir, 'parceiro-salas.png', size);
  });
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
  final image = await tester.runAsync(
    () =>
        (layer! as OffsetLayer).toImage(Offset.zero & view.size, pixelRatio: 1),
  );
  expect(image!.width, expected.width.round(), reason: name);
  final bytes = await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.png),
  );
  File('${dir.path}/$name').writeAsBytesSync(bytes!.buffer.asUint8List());
  image.dispose();
}

Future<void> _loadFonts() async {
  const dir = '/home/ubuntu/flutter/bin/cache/artifacts/material_fonts';
  if (!File('$dir/Roboto-Regular.ttf').existsSync()) {
    return;
  }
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
