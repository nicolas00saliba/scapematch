import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch_parceiro/features/partner/data/network_unit_client.dart';
import 'package:scapematch_parceiro/features/partner/domain/network_unit.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_account.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_network_units_screen.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_session.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

class _FakeNetwork implements NetworkUnitClient {
  _FakeNetwork(this.units, {this.hold});

  List<NetworkUnitOffer> units;
  final Completer<void>? hold;
  final adopted = <List<Map<String, String>>>[];

  @override
  Future<List<NetworkUnitOffer>> list(String venueId) async => units;

  @override
  Future<int> adopt({
    required String sourceVenueId,
    required List<Map<String, String>> units,
  }) async {
    adopted.add(units);
    final chosen = {for (final unit in units) unit['venue_id']};
    this.units = [
      for (final unit in this.units)
        if (!chosen.contains(unit.venueId)) unit,
    ];
    if (hold != null) await hold!.future;
    return units.length;
  }
}

class _GateSession extends PartnerSessionController {
  _GateSession(this.houseId);

  final String houseId;

  @override
  PartnerAccount? build() => PartnerAccount(
    email: 'rede@example.com',
    houseId: houseId,
    houseName: 'Unidade',
    venueStatus: 'approved',
  );

  @override
  Future<void> reload({String? venueId}) async {}
}

const _park = NetworkUnitOffer(
  venueId: 'u2',
  name: 'ParkShopping',
  cityName: 'Brasília',
  stateCode: 'DF',
  neighborhood: 'Guará',
  needsPostalCode: false,
  needsPhone: false,
);

const _tagua = NetworkUnitOffer(
  venueId: 'u3',
  name: 'Taguatinga',
  cityName: 'Brasília',
  stateCode: 'DF',
  neighborhood: 'Taguatinga',
  needsPostalCode: false,
  needsPhone: false,
);

void main() {
  setUp(() {
    scapeUsesLiveBackend = true;
  });

  tearDown(() {
    scapeUsesLiveBackend = false;
  });

  test('bairro não se repete quando a cidade vem vazia', () {
    const unit = NetworkUnitOffer(
      venueId: 'u9',
      name: 'Sem cidade',
      cityName: '',
      stateCode: '',
      neighborhood: 'Centro',
      needsPostalCode: false,
      needsPhone: false,
    );
    expect(unit.place, isEmpty);
    expect(unit.locationLabel, 'Centro');
    expect(unit.locationLabel, isNot(contains('Centro · Centro')));
  });

  testWidgets('checkbox fica desabilitado enquanto a adoção corre', (
    tester,
  ) async {
    final hold = Completer<void>();
    final api = _FakeNetwork([_park, _tagua], hold: hold);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [networkUnitClientProvider.overrideWithValue(api)],
        child: MaterialApp(
          home: PartnerNetworkUnitsScreen(
            sourceVenueId: 'u1',
            units: api.units,
            onDone: () async {},
            onSkip: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(PartnerKeys.partnerNetworkConfirm));
    await tester.pump();

    final tile = tester.widget<CheckboxListTile>(
      find.byKey(PartnerKeys.partnerNetworkUnit('u2')),
    );
    expect(tile.onChanged, isNull);

    hold.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('adoção parcial confirma e não reabre as restantes', (
    tester,
  ) async {
    final api = _FakeNetwork([_park, _tagua]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          networkUnitClientProvider.overrideWithValue(api),
          partnerSessionProvider.overrideWith(() => _GateSession('u1')),
        ],
        child: const MaterialApp(
          home: PartnerNetworkOfferGate(venueId: 'u1', child: Text('painel')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(PartnerMessages.networkOfferTitle), findsOneWidget);

    await tester.tap(find.byKey(PartnerKeys.partnerNetworkUnit('u3')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(PartnerKeys.partnerNetworkConfirm));
    await tester.pumpAndSettle();

    expect(api.adopted, hasLength(1));
    expect(api.adopted.single.single['venue_id'], 'u2');
    expect(find.byKey(PartnerKeys.partnerNetworkSuccess), findsOneWidget);
    expect(find.text(PartnerMessages.networkAdoptedTitle), findsOneWidget);
    expect(find.text(PartnerMessages.networkOfferTitle), findsNothing);

    await tester.tap(find.byKey(PartnerKeys.partnerNetworkContinue));
    await tester.pumpAndSettle();
    expect(find.text('painel'), findsOneWidget);
    expect(find.text('Taguatinga'), findsNothing);
  });

  testWidgets('Agora não vale ao trocar de unidade no seletor', (tester) async {
    final api = _FakeNetwork([_park, _tagua]);
    final venueId = ValueNotifier('u1');
    addTearDown(venueId.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          networkUnitClientProvider.overrideWithValue(api),
          partnerSessionProvider.overrideWith(() => _GateSession('u1')),
        ],
        child: MaterialApp(
          home: ValueListenableBuilder<String>(
            valueListenable: venueId,
            builder: (context, id, _) =>
                PartnerNetworkOfferGate(venueId: id, child: Text('painel-$id')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(PartnerKeys.partnerNetworkSkip));
    await tester.pumpAndSettle();
    expect(find.text('painel-u1'), findsOneWidget);

    venueId.value = 'u2';
    await tester.pumpAndSettle();
    expect(find.text('painel-u2'), findsOneWidget);
    expect(find.text(PartnerMessages.networkOfferTitle), findsNothing);
  });
}
