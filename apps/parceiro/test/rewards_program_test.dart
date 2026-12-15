import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_account.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

import 'support/pump_parceiro.dart';

void main() {
  testWidgets('a casa abre o programa de recompensas', (tester) async {
    const size = Size(390, 844);
    if (Platform.environment['SCAPEMATCH_REWARD_SHOTS'] == '1') {
      await _loadFonts();
    }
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

    final tab = find.widgetWithText(ChoiceChip, PartnerMessages.rewards);
    await tester.scrollUntilVisible(
      tab,
      200,
      scrollable: find.byWidgetPredicate(
        (widget) => widget is Scrollable && widget.axis == Axis.horizontal,
      ),
    );
    await tester.tap(tab);
    await tester.pumpAndSettle();

    expect(find.text('Programa de Recompensas'), findsOneWidget);
    expect(find.text('PARA CASAS PARCEIRAS'), findsOneWidget);
    expect(find.textContaining('5% em crédito'), findsWidgets);
    expect(find.textContaining('própria casa'), findsOneWidget);
    expect(find.textContaining('uma vez'), findsOneWidget);

    if (Platform.environment['SCAPEMATCH_REWARD_SHOTS'] == '1') {
      final dir = Directory('/opt/cursor/artifacts')..createSync(recursive: true);
      await tester.pump();
      final view = tester.binding.renderViews.first;
      // ignore: invalid_use_of_protected_member
      final layer = view.layer;
      final image = await tester.runAsync(
        () => (layer! as OffsetLayer).toImage(Offset.zero & size, pixelRatio: 1),
      );
      final bytes = await tester.runAsync(
        () => image!.toByteData(format: ui.ImageByteFormat.png),
      );
      File('${dir.path}/parceiro-recompensas-390.png').writeAsBytesSync(
        bytes!.buffer.asUint8List(),
      );
      image!.dispose();
    }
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
