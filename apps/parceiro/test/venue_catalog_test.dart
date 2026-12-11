import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch_parceiro/features/partner/domain/venue_catalog.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

import 'support/pump_parceiro.dart';

void main() {
  test('a busca ignora acento e acha nome parecido', () {
    final hits = searchVenueCatalog(partnerCatalogSample, 'puzle');
    expect(hits.map((house) => house.id), contains('puzzle'));
    final fabrica = searchVenueCatalog(partnerCatalogSample, 'fábrica');
    expect(fabrica.single.id, 'fabrica');
  });

  test('nome parecido na mesma cidade sugere a ficha', () {
    final hit = suggestCatalogHouse(
      houses: partnerCatalogSample,
      name: 'Puzzle Room Escape',
      cityId: 'curitiba',
    );
    expect(hit?.id, 'puzzle');
    final otherCity = suggestCatalogHouse(
      houses: partnerCatalogSample,
      name: 'Fábrica Escape Room',
      cityId: 'curitiba',
    );
    expect(otherCity, isNull);
  });

  testWidgets('escolher a casa pede a reivindicação e a nova fica de fora', (
    tester,
  ) async {
    await tester.runAsync(_loadFonts);
    await pumpParceiro(tester, size: const Size(390, 1600));
    await tester.tap(find.byKey(PartnerKeys.partnerSignup));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(PartnerKeys.catalogSearch), 'ninja');
    await tester.pump();
    expect(find.text('Ninja Escape'), findsOneWidget);
    await tester.tap(find.byKey(PartnerKeys.catalogHit('ninja')));
    await tester.pump();
    expect(find.text(PartnerMessages.claimOfferTitle), findsOneWidget);
    await _shot(tester, 'parceiro-qual-e-a-sua-casa-390.png');
    await tester.tap(find.byKey(PartnerKeys.catalogClaim));
    await tester.pump();
    expect(find.text(PartnerMessages.catalogClaimSent), findsOneWidget);
  });

  testWidgets('casa nova abre o cadastro', (tester) async {
    await tester.runAsync(_loadFonts);
    await pumpParceiro(tester, size: const Size(390, 1600));
    await tester.tap(find.byKey(PartnerKeys.partnerSignup));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(PartnerKeys.partnerNewHouse));
    await tester.pumpAndSettle();
    expect(find.text(PartnerMessages.venueName), findsOneWidget);
    await tester.enterText(find.byKey(PartnerKeys.venueName), 'Puzzle Room');
    await tester.enterText(find.byKey(PartnerKeys.venuePostalCode), '80010000');
    await tester.enterText(find.byKey(PartnerKeys.venueNumber), '10');
    await tester.enterText(find.byKey(PartnerKeys.venueDocument), '12345678901');
    await tester.tap(find.byKey(PartnerKeys.venueCheck));
    await tester.pumpAndSettle();
    expect(find.text(PartnerMessages.isThisHouse), findsOneWidget);
    await _shot(tester, 'parceiro-e-esta-390.png');
  });
}

Future<void> _loadFonts() async {
  const dir = '/home/ubuntu/sdk/flutter/bin/cache/artifacts/material_fonts';
  if (!File('$dir/Roboto-Regular.ttf').existsSync()) return;
  Future<ByteData> bytes(String file) async {
    final data = File('$dir/$file').readAsBytesSync();
    return ByteData.view(Uint8List.fromList(data).buffer);
  }

  final roboto = FontLoader('Roboto')
    ..addFont(bytes('Roboto-Regular.ttf'))
    ..addFont(bytes('Roboto-Medium.ttf'))
    ..addFont(bytes('Roboto-Bold.ttf'));
  await roboto.load();
}

Future<void> _shot(WidgetTester tester, String name) async {
  if (Platform.environment['SCAPEMATCH_PARTNER_SHOTS'] != '1') return;
  final dir = Directory('/opt/cursor/artifacts')..createSync(recursive: true);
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
