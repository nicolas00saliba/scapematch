import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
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
  var listed = 0;

  @override
  Future<List<NetworkUnitOffer>> list(String venueId) async {
    listed += 1;
    return units;
  }

  @override
  Future<int> adopt({
    required String sourceVenueId,
    required List<Map<String, String>> units,
  }) async {
    adopted.add(units);
    return units.length;
  }
}

const _units = [
  NetworkUnitOffer(
    venueId: 'u2',
    name: '60 Minutos ParkShopping',
    cityName: 'Brasília',
    stateCode: 'DF',
    neighborhood: 'Guará',
    needsPostalCode: false,
    needsPhone: false,
    postalCode: '71219900',
    phone: '6133330002',
  ),
  NetworkUnitOffer(
    venueId: 'u3',
    name: '60 Minutos Taguatinga',
    cityName: 'Brasília',
    stateCode: 'DF',
    neighborhood: 'Taguatinga',
    needsPostalCode: true,
    needsPhone: true,
  ),
  NetworkUnitOffer(
    venueId: 'u4',
    name: '60 Minutos Santa Úrsula',
    cityName: 'Ribeirão Preto',
    stateCode: 'SP',
    neighborhood: 'Higienópolis',
    needsPostalCode: false,
    needsPhone: true,
    postalCode: '14010040',
  ),
];

Future<void> _pump(
  WidgetTester tester,
  _FakeNetwork api, {
  required VoidCallback onSkip,
  required Future<void> Function() onDone,
}) async {
  tester.view.physicalSize = const Size(420, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [networkUnitClientProvider.overrideWithValue(api)],
      child: MaterialApp(
        home: RepaintBoundary(
          child: PartnerNetworkUnitsScreen(
            sourceVenueId: 'u1',
            units: api.units,
            onDone: onDone,
            onSkip: onSkip,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    const candidates = [
      '/opt/flutter/bin/cache/artifacts/material_fonts',
      '/home/ubuntu/sdk/flutter/bin/cache/artifacts/material_fonts',
    ];
    String? root;
    for (final candidate in candidates) {
      if (File('$candidate/Roboto-Regular.ttf').existsSync()) {
        root = candidate;
        break;
      }
    }
    if (root == null) return;
    final fonts = root;
    Future<ByteData> bytes(String name) async {
      final data = File('$fonts/$name').readAsBytesSync();
      return ByteData.view(Uint8List.fromList(data).buffer);
    }

    final roboto = FontLoader('Roboto')
      ..addFont(bytes('Roboto-Regular.ttf'))
      ..addFont(bytes('Roboto-Medium.ttf'))
      ..addFont(bytes('Roboto-Bold.ttf'));
    await roboto.load();
    if (File('$fonts/MaterialIcons-Regular.otf').existsSync()) {
      final icons = FontLoader('MaterialIcons')
        ..addFont(bytes('MaterialIcons-Regular.otf'));
      await icons.load();
    }
  });

  test('lê a lista da rede e ignora linha incompleta', () {
    final units = networkUnitsFromRpc([
      {
        'venue_id': 'u2',
        'venue_name': 'ParkShopping',
        'city_name': 'Brasília',
        'state_code': 'DF',
        'neighborhood': 'Guará',
        'needs_postal_code': false,
        'needs_phone': true,
        'postal_code': '71219900',
      },
      {'venue_name': 'sem id'},
    ]);
    expect(units, hasLength(1));
    expect(units.single.place, 'Brasília/DF');
    expect(units.single.needsPhone, isTrue);
  });

  testWidgets('mostra as outras unidades marcadas e Agora não não adota', (
    tester,
  ) async {
    final api = _FakeNetwork(_units);
    var skipped = false;
    var done = false;
    await _pump(
      tester,
      api,
      onSkip: () => skipped = true,
      onDone: () async => done = true,
    );

    expect(find.text(PartnerMessages.networkOfferTitle), findsOneWidget);
    expect(find.textContaining('EscapeMatch'), findsOneWidget);
    expect(find.text('60 Minutos ParkShopping'), findsOneWidget);
    expect(find.text('60 Minutos Taguatinga'), findsOneWidget);
    expect(find.text('60 Minutos Santa Úrsula'), findsOneWidget);
    await _shot(tester, 'parceiro-rede-unidades');
    expect(
      tester
          .widget<CheckboxListTile>(
            find.byKey(PartnerKeys.partnerNetworkUnit('u2')),
          )
          .value,
      isTrue,
    );

    await tester.tap(find.byKey(PartnerKeys.partnerNetworkSkip));
    await tester.pumpAndSettle();
    expect(skipped, isTrue);
    expect(done, isFalse);
    expect(api.adopted, isEmpty);
  });

  testWidgets('pede CEP e telefone que faltam antes de confirmar', (
    tester,
  ) async {
    final api = _FakeNetwork(_units);
    var done = false;
    await _pump(tester, api, onSkip: () {}, onDone: () async => done = true);

    await tester.tap(find.byKey(PartnerKeys.partnerNetworkConfirm));
    await tester.pumpAndSettle();
    expect(find.byKey(PartnerKeys.partnerNetworkError), findsOneWidget);
    expect(api.adopted, isEmpty);
    expect(done, isFalse);

    await tester.enterText(
      find.byKey(PartnerKeys.partnerNetworkCep('u3')),
      '72000000',
    );
    await tester.enterText(
      find.byKey(PartnerKeys.partnerNetworkPhone('u3')),
      '61988880003',
    );
    await tester.enterText(
      find.byKey(PartnerKeys.partnerNetworkPhone('u4')),
      '16988880004',
    );
    await tester.tap(find.byKey(PartnerKeys.partnerNetworkConfirm));
    await tester.pumpAndSettle();

    expect(done, isTrue);
    expect(api.adopted, hasLength(1));
    expect(api.adopted.single.map((unit) => unit['venue_id']), [
      'u2',
      'u3',
      'u4',
    ]);
  });
}

Future<void> _shot(WidgetTester tester, String name) async {
  final dir = Directory('/opt/cursor/artifacts');
  if (!dir.existsSync()) return;
  await tester.pump();
  final boundary = tester.renderObject(
    find.byType(RepaintBoundary).first,
  ) as RenderRepaintBoundary;
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
  if (image == null) return;
  final bytes = await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.png),
  );
  image.dispose();
  if (bytes == null) return;
  File('${dir.path}/$name.png').writeAsBytesSync(bytes.buffer.asUint8List());
}
