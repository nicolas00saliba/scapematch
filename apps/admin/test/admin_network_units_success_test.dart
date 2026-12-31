import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch_admin/admin_network_units.dart';

class _FakeNetwork implements AdminNetworkUnitsApi {
  _FakeNetwork(this.units);

  List<AdminNetworkUnit> units;

  @override
  Future<List<AdminNetworkUnit>> list(String venueId) async => units;

  @override
  Future<void> adopt(
    String sourceVenueId,
    List<Map<String, String>> units,
  ) async {
    this.units = const [];
  }
}

void main() {
  testWidgets('juntar todas mantém a mensagem de sucesso visível', (
    tester,
  ) async {
    final api = _FakeNetwork(const [
      AdminNetworkUnit(
        venueId: 'u2',
        name: 'ParkShopping',
        cityName: 'Brasília',
        needsPostalCode: false,
        needsPhone: false,
      ),
    ]);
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

    expect(find.byKey(const Key('admin-rede-unidades')), findsOneWidget);
    expect(find.byKey(const Key('admin-rede-aviso')), findsOneWidget);
    expect(find.text('Unidades da rede juntadas nesta conta.'), findsOneWidget);
  });
}
