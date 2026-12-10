import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/ui/pull_to_refresh.dart';
import 'package:scapematch/features/catalog/data/fake_catalog_repository.dart';
import 'package:scapematch/features/groups/data/fake_group_repository.dart';
import 'package:scapematch/providers/repositories.dart';
import 'package:scapematch_parceiro/features/partner/data/partner_repository.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_account.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_snapshot.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_session.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

import 'support/pump_parceiro.dart';

/// O painel de demonstração, contando quantas vezes foi lido de novo.
class _CountingDesk extends PartnerRepository {
  _CountingDesk({
    required super.groups,
    required super.catalog,
    required super.database,
    required super.clock,
    this.failFromLoad,
  });

  /// A partir desta leitura, o painel falha (rede caiu).
  final int? failFromLoad;
  int loads = 0;

  @override
  Future<PartnerSnapshot> load(
    String houseId, {
    VenueFiscalProfile fiscal = demoHouseFiscal,
  }) {
    loads += 1;
    final limit = failFromLoad;
    if (limit != null && loads >= limit) {
      throw StateError('sem rede');
    }
    return super.load(houseId, fiscal: fiscal);
  }
}

Future<_CountingDesk> _openDesk(
  WidgetTester tester, {
  int? failFromLoad,
}) async {
  late _CountingDesk desk;
  await pumpParceiro(
    tester,
    size: const Size(390, 1400),
    overrides: [
      partnerRepositoryProvider.overrideWith((ref) {
        desk = _CountingDesk(
          groups: ref.watch(groupRepositoryProvider) as FakeGroupRepository,
          catalog:
              ref.watch(catalogRepositoryProvider) as FakeCatalogRepository,
          database: ref.watch(fakeDatabaseProvider),
          clock: ref.watch(clockProvider),
          failFromLoad: failFromLoad,
        );
        return desk;
      }),
    ],
  );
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
  return desk;
}

Future<void> _pullDown(WidgetTester tester, Finder scrollable) async {
  await tester.drag(scrollable, const Offset(0, 700));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Saldo: puxar para baixo relê o painel da casa', (tester) async {
    final desk = await _openDesk(tester);
    final before = desk.loads;
    expect(before, greaterThan(0));
    expect(find.byType(RefreshIndicator), findsOneWidget);

    await _pullDown(tester, find.byKey(PartnerKeys.reservationsLedger));

    expect(desk.loads, before + 1);
    expect(find.byKey(PartnerKeys.reservationsLedger), findsOneWidget);
  });

  testWidgets('Salas: o gesto também relê o painel', (tester) async {
    final desk = await _openDesk(tester);
    final tab = find.text(PartnerMessages.rooms).first;
    await tester.ensureVisible(tab);
    await tester.pumpAndSettle();
    await tester.tap(tab);
    await tester.pumpAndSettle();
    final before = desk.loads;

    await _pullDown(tester, find.text(PartnerMessages.roomsTitle));

    expect(desk.loads, before + 1);
    expect(find.text(PartnerMessages.roomsTitle), findsOneWidget);
  });

  testWidgets('se a leitura falha, avisa e a tela mantém os dados antigos', (
    tester,
  ) async {
    final desk = await _openDesk(tester, failFromLoad: 2);
    final before = desk.loads;
    expect(find.byKey(PartnerKeys.reservationsLedger), findsOneWidget);

    await _pullDown(tester, find.byKey(PartnerKeys.reservationsLedger));

    expect(desk.loads, before + 1);
    expect(find.text(pullRefreshErrorMessage), findsOneWidget);
    expect(find.byKey(PartnerKeys.reservationsLedger), findsOneWidget);
    expect(find.text(PartnerMessages.couldNotOpen), findsNothing);
  });
}
