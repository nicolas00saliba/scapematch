import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch_parceiro/features/partner/data/unit_house_profile_client.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_unit_house_card.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

class _FakeProfile implements UnitHouseProfileClient {
  UnitHouseProfile profile = const UnitHouseProfile(
    venueId: 'pier',
    postalCode: '70297000',
    phone: '6133330102',
    streetAddress: 'Pier 21',
    addressNumber: '2',
    documentKind: 'cnpj',
    documentNumber: '30120000000277',
    incomeValue: '8000',
    companyType: 'LIMITED',
    cancelWindowMinutes: 360,
    networkCancelWindowMinutes: 360,
    networkKey: '60-minutos-escape-game',
    headquartersDocument: '30120000000196',
  );

  Map<String, String>? savedFiscal;
  int? savedMinutes;
  bool? usedNetwork;

  @override
  Future<UnitHouseProfile?> load(String venueId) async => profile;

  @override
  Future<UnitHouseProfile?> saveFiscal({
    required String venueId,
    required String postalCode,
    required String phone,
    required String streetAddress,
    required String addressNumber,
    required String documentKind,
    required String documentNumber,
    required String incomeValue,
    required String companyType,
  }) async {
    savedFiscal = {'phone': phone, 'document_number': documentNumber};
    profile = UnitHouseProfile(
      venueId: venueId,
      postalCode: postalCode,
      phone: phone,
      streetAddress: streetAddress,
      addressNumber: addressNumber,
      documentKind: documentKind,
      documentNumber: documentNumber,
      incomeValue: incomeValue,
      companyType: companyType,
      cancelWindowMinutes: profile.cancelWindowMinutes,
      networkCancelWindowMinutes: profile.networkCancelWindowMinutes,
      networkKey: profile.networkKey,
      headquartersDocument: profile.headquartersDocument,
    );
    return profile;
  }

  @override
  Future<UnitHouseProfile?> saveCancelWindow({
    required String venueId,
    required int minutes,
    required bool useNetwork,
  }) async {
    savedMinutes = minutes;
    usedNetwork = useNetwork;
    return profile;
  }
}

void main() {
  setUp(() {
    scapeUsesLiveBackend = true;
  });
  tearDown(() {
    scapeUsesLiveBackend = false;
  });

  testWidgets('edita CNPJ e janela da unidade depois da adoção', (
    tester,
  ) async {
    final api = _FakeProfile();
    tester.view.physicalSize = const Size(420, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [unitHouseProfileClientProvider.overrideWithValue(api)],
        child: const MaterialApp(
          home: Scaffold(body: PartnerUnitHouseCard(venueId: 'pier')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(PartnerKeys.unitHouseProfile), findsOneWidget);
    expect(find.text(PartnerMessages.unitFiscalTitle), findsOneWidget);
    expect(find.textContaining('nota fiscal'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, PartnerMessages.networkPhoneLabel),
      '6133330199',
    );
    await tester.tap(find.byKey(PartnerKeys.unitFiscalSave));
    await tester.pumpAndSettle();
    expect(api.savedFiscal?['phone'], '6133330199');
    expect(api.savedFiscal?['document_number'], '30120000000277');

    await tester.enterText(
      find.widgetWithText(TextField, PartnerMessages.unitCancelHoursLabel),
      '2',
    );
    await tester.tap(find.byKey(PartnerKeys.unitCancelSave));
    await tester.pumpAndSettle();
    expect(api.savedMinutes, 120);
    expect(api.usedNetwork, isFalse);

    expect(find.text(PartnerMessages.unitCancelLimitHint), findsOneWidget);
    expect(find.textContaining('reservas novas'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, PartnerMessages.unitCancelHoursLabel),
      '49',
    );
    await tester.tap(find.byKey(PartnerKeys.unitCancelSave));
    await tester.pumpAndSettle();
    expect(find.text('A janela vai de 0 a 48 horas.'), findsOneWidget);
    expect(api.savedMinutes, 120);
  });

  testWidgets('CNPJ com dígito inválido não grava', (tester) async {
    final api = _FakeProfile();
    tester.view.physicalSize = const Size(420, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [unitHouseProfileClientProvider.overrideWithValue(api)],
        child: const MaterialApp(
          home: Scaffold(body: PartnerUnitHouseCard(venueId: 'pier')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, PartnerMessages.networkDocumentLabel),
      '30120000000291',
    );
    await tester.tap(find.byKey(PartnerKeys.unitFiscalSave));
    await tester.pumpAndSettle();
    expect(find.text(PartnerMessages.unitDocumentInvalid), findsOneWidget);
    expect(api.savedFiscal, isNull);
  });

  testWidgets('unidade suspensa ou desativada não edita dados nem janela', (
    tester,
  ) async {
    final api = _FakeProfile()
      ..profile = const UnitHouseProfile(
        venueId: 'pier',
        postalCode: '70297000',
        phone: '6133330102',
        streetAddress: 'Pier 21',
        addressNumber: '2',
        documentKind: 'cnpj',
        documentNumber: '30120000000277',
        incomeValue: '8000',
        companyType: 'LIMITED',
        cancelWindowMinutes: 360,
        networkCancelWindowMinutes: 360,
        networkKey: '60-minutos-escape-game',
        headquartersDocument: '30120000000196',
        suspended: true,
      );
    tester.view.physicalSize = const Size(420, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [unitHouseProfileClientProvider.overrideWithValue(api)],
        child: const MaterialApp(
          home: Scaffold(body: PartnerUnitHouseCard(venueId: 'pier')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(PartnerKeys.unitHouseUnavailable), findsOneWidget);
    expect(find.text(PartnerMessages.unitUnavailable), findsOneWidget);
    expect(
      tester
          .widget<TextField>(
            find.widgetWithText(TextField, PartnerMessages.networkPhoneLabel),
          )
          .enabled,
      isFalse,
    );
    expect(
      tester
          .widget<FilledButton>(find.byKey(PartnerKeys.unitFiscalSave))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<FilledButton>(find.byKey(PartnerKeys.unitCancelSave))
          .onPressed,
      isNull,
    );

    await tester.tap(find.byKey(PartnerKeys.unitFiscalSave));
    await tester.tap(find.byKey(PartnerKeys.unitCancelSave));
    await tester.pumpAndSettle();
    expect(api.savedFiscal, isNull);
    expect(api.savedMinutes, isNull);
  });
}
