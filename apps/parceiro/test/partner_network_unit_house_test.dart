import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch_parceiro/features/partner/data/network_unit_client.dart';
import 'package:scapematch_parceiro/features/partner/domain/network_unit.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_network_units_screen.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

class _FakeNetwork implements NetworkUnitClient {
  _FakeNetwork(this.units);

  final List<NetworkUnitOffer> units;
  final adopted = <List<Map<String, String>>>[];

  @override
  Future<List<NetworkUnitOffer>> list(String venueId) async => units;

  @override
  Future<int> adopt({
    required String sourceVenueId,
    required List<Map<String, String>> units,
  }) async {
    adopted.add(units);
    return units.length;
  }
}

const _pier = NetworkUnitOffer(
  venueId: 'pier',
  name: '60 Minutos Píer 21',
  cityName: 'Brasília',
  stateCode: 'DF',
  neighborhood: 'Asa Sul',
  needsPostalCode: false,
  needsPhone: false,
  postalCode: '70297000',
  phone: '6133330102',
  streetAddress: 'Pier 21',
  headquartersDocument: '30120000000191',
  headquartersIncome: '12000',
);

Future<void> _pump(WidgetTester tester, _FakeNetwork api) async {
  tester.view.physicalSize = const Size(420, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [networkUnitClientProvider.overrideWithValue(api)],
      child: MaterialApp(
        home: PartnerNetworkUnitsScreen(
          sourceVenueId: 'park',
          units: api.units,
          onDone: () async {},
          onSkip: () {},
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('escolhe CNPJ próprio da unidade e envia o documento dela', (
    tester,
  ) async {
    final api = _FakeNetwork(const [_pier]);
    await _pump(tester, api);

    expect(
      find.text(PartnerMessages.networkDocumentHeadquarters),
      findsOneWidget,
    );
    await tester.tap(find.text(PartnerMessages.networkDocumentOwn));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(PartnerKeys.partnerNetworkDocument('pier')),
      '30120000000291',
    );
    await tester.enterText(
      find.widgetWithText(TextField, PartnerMessages.networkIncomeLabel),
      '8000',
    );
    await tester.tap(find.byKey(PartnerKeys.partnerNetworkConfirm));
    await tester.pumpAndSettle();

    expect(api.adopted, hasLength(1));
    expect(api.adopted.single.single['document_mode'], 'own');
    expect(api.adopted.single.single['document_number'], '30120000000291');
    expect(api.adopted.single.single['venue_id'], 'pier');
  });

  testWidgets('CNPJ da matriz não pede o documento de novo', (tester) async {
    final api = _FakeNetwork(const [_pier]);
    await _pump(tester, api);
    await tester.tap(find.byKey(PartnerKeys.partnerNetworkConfirm));
    await tester.pumpAndSettle();
    expect(api.adopted.single.single['document_mode'], 'headquarters');
    expect(api.adopted.single.single.containsKey('document_number'), isFalse);
  });
}
