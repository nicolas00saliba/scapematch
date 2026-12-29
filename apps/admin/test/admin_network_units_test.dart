import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch_admin/admin_network_units.dart';

class _FakeNetwork implements AdminNetworkUnitsApi {
  _FakeNetwork(this.units);

  List<AdminNetworkUnit> units;
  final adopted = <List<Map<String, String>>>[];

  @override
  Future<List<AdminNetworkUnit>> list(String venueId) async => units;

  @override
  Future<void> adopt(
    String sourceVenueId,
    List<Map<String, String>> units,
  ) async {
    adopted.add(units);
    this.units = const [];
  }
}

Future<void> _pump(WidgetTester tester, _FakeNetwork api) async {
  tester.view.physicalSize = const Size(900, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [adminNetworkUnitsApiProvider.overrideWithValue(api)],
      child: const MaterialApp(
        home: Scaffold(body: AdminNetworkUnitsCard(venueId: 'u1')),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('sem unidade solta da rede, o cartão some', (tester) async {
    await _pump(tester, _FakeNetwork(const []));
    expect(find.byKey(const Key('admin-rede-unidades')), findsNothing);
  });

  testWidgets('junta as unidades marcadas pelo mesmo RPC', (tester) async {
    final api = _FakeNetwork(const [
      AdminNetworkUnit(
        venueId: 'u2',
        name: '60 Minutos ParkShopping',
        cityName: 'Brasília',
        needsPostalCode: false,
        needsPhone: false,
      ),
    ]);
    await _pump(tester, api);
    expect(find.text('Unidades da mesma rede'), findsOneWidget);
    await tester.tap(find.byKey(const Key('admin-juntar-rede')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'JUNTAR');
    await tester.pumpAndSettle();
    final buttons = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byWidgetPredicate(
        (widget) => widget is FilledButton || widget is ElevatedButton,
      ),
    );
    await tester.tap(buttons.last);
    await tester.pumpAndSettle();
    expect(api.adopted, hasLength(1));
    expect(api.adopted.single.single['venue_id'], 'u2');
  });
}
