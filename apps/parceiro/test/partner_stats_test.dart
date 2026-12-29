import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/features/catalog/data/fake_catalog_repository.dart';
import 'package:scapematch/features/groups/data/fake_group_repository.dart';
import 'package:scapematch_parceiro/features/partner/data/partner_metrics_gateway.dart';
import 'package:scapematch_parceiro/features/partner/data/partner_repository.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_account.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_stats_screen.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

import 'support/pump_parceiro.dart';
import 'support/sample_clock.dart';

void main() {
  test('o recorte de exemplo não inclui nome nem e-mail de jogador', () async {
    final database = loadSampleDatabase();
    final partner = PartnerRepository(
      groups: FakeGroupRepository(
        database,
        clock: loadSampleClock(),
        latency: Duration.zero,
      ),
      catalog: FakeCatalogRepository(database, latency: Duration.zero),
      database: database,
      clock: loadSampleClock(),
    );
    final snap = await partner.load(SampleIds.houseCwbRuaXv);
    final metrics = metricsFromSnapshot(
      snap,
      from: snap.now.subtract(const Duration(days: 29)),
      to: snap.now,
    );
    final encoded = metrics.summary.toString() + metrics.rooms.toString();
    expect(encoded.toLowerCase(), isNot(contains('email')));
    expect(metrics.summary.groupsCreated, greaterThanOrEqualTo(0));
  });

  testWidgets('a aba Estatísticas mostra funil, período e a seção MCP', (
    tester,
  ) async {
    await pumpParceiro(tester);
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

    await tester.ensureVisible(find.text(PartnerMessages.stats));
    await tester.tap(find.text(PartnerMessages.stats));
    await tester.pumpAndSettle();

    expect(find.byKey(PartnerKeys.statsScreen), findsOneWidget);
    expect(find.text(PartnerMessages.statsTitle), findsOneWidget);
    expect(find.text(PartnerMessages.statsFunnel), findsOneWidget);
    expect(find.byKey(PartnerKeys.statsPeriod(7)), findsOneWidget);
    expect(find.byKey(PartnerKeys.statsPeriod(30)), findsOneWidget);
    expect(find.byKey(PartnerKeys.statsPeriod(90)), findsOneWidget);

    await tester.tap(find.byKey(PartnerKeys.statsPeriod(7)));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ChoiceChip>(find.byKey(PartnerKeys.statsPeriod(7)))
          .selected,
      isTrue,
    );

    await tester.drag(
      find.byKey(PartnerKeys.statsScreen),
      const Offset(0, -1800),
    );
    await tester.pumpAndSettle();
    expect(find.text(PartnerMessages.statsApiTitle), findsOneWidget);
    expect(find.byKey(PartnerKeys.statsCopyRest), findsOneWidget);
    expect(find.byKey(PartnerKeys.statsCopyMcp), findsOneWidget);
    await tester.ensureVisible(find.byKey(PartnerKeys.statsCreateKey));
    await tester.tap(find.byKey(PartnerKeys.statsCreateKey));
    await tester.pumpAndSettle();
    expect(find.byKey(PartnerKeys.statsFreshKey), findsOneWidget);
    expect(find.textContaining('emk_'), findsWidgets);

    expect(find.byKey(PartnerKeys.statsCopyKey), findsOneWidget);
    expect(find.byKey(PartnerKeys.statsCopyRest), findsOneWidget);
    expect(find.byKey(PartnerKeys.statsCopyMcp), findsOneWidget);
  });

  testWidgets('período vazio continua mostrando o funil zerado', (
    tester,
  ) async {
    final database = loadSampleDatabase();
    final partner = PartnerRepository(
      groups: FakeGroupRepository(
        database,
        clock: loadSampleClock(),
        latency: Duration.zero,
      ),
      catalog: FakeCatalogRepository(database, latency: Duration.zero),
      database: database,
      clock: loadSampleClock(),
    );
    final snap = await partner.load(SampleIds.houseCwbRuaXv);
    final gateway = MemoryPartnerMetricsGateway();
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PartnerStatsSection(snapshot: snap, gateway: gateway),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Visualizações da casa · 0'), findsOneWidget);
    expect(find.text(PartnerMessages.statsEmptyPeriod), findsWidgets);
  });
}
