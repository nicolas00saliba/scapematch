import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:scapematch_parceiro/features/partner/data/photo_picker.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_account.dart';
import 'package:scapematch_parceiro/features/partner/domain/venue_cover.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

import 'support/pump_parceiro.dart';

Uint8List _jpeg({required int width, required int height}) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(15, 76, 74));
  return Uint8List.fromList(img.encodeJpg(image, quality: 80));
}

class _Picker implements PhotoPicker {
  _Picker(this.bytes);

  final Uint8List bytes;

  @override
  Future<RoomPhotoPick> pick() async => RoomPhotoPick([bytes]);
}

Future<void> _login(WidgetTester tester) async {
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
}

void main() {
  test('capa 16:9 no tamanho mínimo passa', () {
    expect(validateVenueCoverJpeg(_jpeg(width: 1280, height: 720)), isNull);
  });

  test('capa quadrada ou pequena é recusada', () {
    expect(
      validateVenueCoverJpeg(_jpeg(width: 800, height: 800)),
      venueCoverAspectMessage,
    );
    expect(
      validateVenueCoverJpeg(_jpeg(width: 640, height: 360)),
      venueCoverSizeMessage,
    );
  });

  testWidgets('a aba Casa mostra o campo Capa da casa e a prévia', (
    tester,
  ) async {
    await pumpParceiro(tester, size: const Size(900, 1800));
    await _login(tester);
    await tester.ensureVisible(find.byKey(PartnerKeys.houseTab));
    await tester.tap(find.byKey(PartnerKeys.houseTab));
    await tester.pumpAndSettle();
    expect(find.byKey(PartnerKeys.venueCoverCard), findsOneWidget);
    expect(find.text(PartnerMessages.venueCoverTitle), findsOneWidget);
    expect(find.byKey(PartnerKeys.venueCoverPreviewPhone), findsOneWidget);
    expect(find.byKey(PartnerKeys.venueCoverPreviewDesktop), findsOneWidget);
    final phone = tester.getSize(
      find.byKey(PartnerKeys.venueCoverPreviewPhone),
    );
    expect(phone.height, 200);
    final desktop = tester.getSize(
      find.byKey(PartnerKeys.venueCoverPreviewDesktop),
    );
    expect(desktop.height, 320);
  });

  testWidgets('enviar capa válida atualiza a prévia', (tester) async {
    await pumpParceiro(
      tester,
      size: const Size(900, 1800),
      overrides: [
        photoPickerProvider.overrideWithValue(
          _Picker(_jpeg(width: 1280, height: 720)),
        ),
      ],
    );
    await _login(tester);
    await tester.ensureVisible(find.byKey(PartnerKeys.houseTab));
    await tester.tap(find.byKey(PartnerKeys.houseTab));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(PartnerKeys.venueCoverPick));
    await tester.pumpAndSettle();
    expect(find.byKey(PartnerKeys.venueCoverError), findsNothing);
    expect(find.byKey(PartnerKeys.venueCoverRemove), findsOneWidget);
  });

  testWidgets('capa fora da proporção avisa e não grava', (tester) async {
    await pumpParceiro(
      tester,
      size: const Size(900, 1800),
      overrides: [
        photoPickerProvider.overrideWithValue(
          _Picker(_jpeg(width: 800, height: 800)),
        ),
      ],
    );
    await _login(tester);
    await tester.ensureVisible(find.byKey(PartnerKeys.houseTab));
    await tester.tap(find.byKey(PartnerKeys.houseTab));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(PartnerKeys.venueCoverPick));
    await tester.pumpAndSettle();
    expect(find.text(venueCoverAspectMessage), findsOneWidget);
  });
}
