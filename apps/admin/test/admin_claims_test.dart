import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/retry.dart';
import 'package:scapematch_admin/admin_api.dart';
import 'package:scapematch_admin/admin_app.dart';
import 'package:scapematch_admin/admin_session.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a fila de dinheiro pede aprovação manual', (tester) async {
    final api = MemoryAdminApi();
    api.referralPayoutsQueue.add(
      const ReferralPayoutRow(
        id: 'pay-1',
        venueName: 'Escape 60',
        amountCents: 1500,
      ),
    );
    await _loadAdminFonts();
    await _pump(tester, api);
    await tester.ensureVisible(find.text('Indicações para pagar'));
    await _shot(tester, 'indicacao-admin-390.png');
    expect(find.text('Indicações para pagar'), findsOneWidget);
    expect(find.text('Aprovar para pagar'), findsOneWidget);
    final approve = find.byKey(const Key('admin-aprovar-indicacao-pay-1'));
    await tester.ensureVisible(approve);
    await tester.pumpAndSettle();
    await tester.tap(approve);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(api.referralPayoutsQueue, isEmpty);
  });

  testWidgets('a fila mostra só o total de pedidos para jogar', (tester) async {
    final api = MemoryAdminApi();
    api.playRequests.add(
      const CatalogPlayRequestRow(
        id: 'cat-escape-60-cwb',
        name: 'Escape 60',
        cityName: 'Curitiba',
        interestCount: 23,
      ),
    );
    await _pump(tester, api);
    expect(find.text('Pedidos para jogar'), findsOneWidget);
    expect(find.text('Escape 60 · Curitiba · 23 pessoas'), findsOneWidget);
    expect(find.textContaining('user'), findsNothing);
  });

  testWidgets('o admin aprova a reivindicação pendente', (tester) async {
    final api = MemoryAdminApi();
    await _pump(tester, api);
    expect(find.text('Ninja Escape'), findsOneWidget);
    expect(find.text('Ninja Escape Room'), findsOneWidget);
    expect(find.byKey(const Key('admin-reivindicacoes')), findsOneWidget);

    await tester.ensureVisible(
      find.byKey(const Key('admin-aprovar-claim-claim-ninja')),
    );
    await tester.tap(find.byKey(const Key('admin-aprovar-claim-claim-ninja')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(api.claims, isEmpty);
    expect(find.text('Ninja Escape Room'), findsNothing);
    expect(find.text('Ninja Escape'), findsOneWidget);
  });

  testWidgets('conflito e casa nova ficam lado a lado', (tester) async {
    final api = MemoryAdminApi();
    api.claims.addAll([
      VenueClaimRow(
        id: 'claim-puzzle-a',
        venueId: 'casa-puzzle',
        venueName: 'Puzzle Room',
        claimantLabel: 'Ana',
        createdAt: DateTime.utc(2026, 12, 1),
        pendingCount: 2,
      ),
      VenueClaimRow(
        id: 'claim-puzzle-b',
        venueId: 'casa-puzzle',
        venueName: 'Puzzle Room',
        claimantLabel: 'Bruno',
        createdAt: DateTime.utc(2026, 12, 2),
        pendingCount: 2,
      ),
      VenueClaimRow(
        id: 'claim-nova',
        venueId: 'casa-nova',
        venueName: 'Casa da Esquina',
        claimantLabel: 'Carla',
        createdAt: DateTime.utc(2026, 12, 3),
        kind: 'nova',
        duplicateName: 'Puzzle Room',
      ),
    ]);
    await _pump(tester, api);
    expect(find.text('Conflito'), findsOneWidget);
    expect(find.text('Ana'), findsOneWidget);
    expect(find.text('Bruno'), findsOneWidget);
    expect(find.text('Casa nova'), findsOneWidget);
    expect(find.text('Possível duplicata: Puzzle Room'), findsOneWidget);
    if (Platform.environment['SCAPEMATCH_PARTNER_SHOTS'] == '1') {
      await tester.runAsync(_loadAdminFonts);
      await _shot(tester, 'admin-fila-390.png');
    }
  });

  testWidgets('o admin recusa a reivindicação pendente', (tester) async {
    final api = MemoryAdminApi();
    await _pump(tester, api);
    await tester.ensureVisible(
      find.byKey(const Key('admin-recusar-claim-claim-ninja')),
    );
    await tester.tap(find.byKey(const Key('admin-recusar-claim-claim-ninja')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(api.claims, isEmpty);
    expect(
      api.audits.any(
        (row) => row.action == 'review_venue_claim' && row.after == 'rejected',
      ),
      isTrue,
    );
  });

  testWidgets('gravar contato oficial exige e-mail ou telefone', (
    tester,
  ) async {
    final api = MemoryAdminApi();
    await _pump(tester, api);
    await tester.tap(find.text('Ninja Escape'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    Future<void> showContact() {
      return Scrollable.ensureVisible(
        tester.element(find.byKey(const Key('admin-gravar-contato'))),
        alignment: 0.5,
      );
    }

    await showContact();
    await tester.pump();
    await tester.tap(find.byKey(const Key('admin-gravar-contato')));
    await tester.pump();
    expect(
      find.text('Informe o e-mail ou o telefone oficial.'),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const Key('admin-contato-email')),
      'oficial@ninja.example',
    );
    await showContact();
    await tester.pump();
    await tester.tap(find.byKey(const Key('admin-gravar-contato')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Contato oficial gravado.'), findsOneWidget);
    expect(api.audits.any((row) => row.action == 'set_venue_contacts'), isTrue);
  });
}

Future<void> _loadAdminFonts() async {
  const dir = '/home/ubuntu/sdk/flutter/bin/cache/artifacts/material_fonts';
  if (!File('$dir/Roboto-Regular.ttf').existsSync()) return;
  Future<ByteData> bytes(String file) async {
    final data = File('$dir/$file').readAsBytesSync();
    return ByteData.view(Uint8List.fromList(data).buffer);
  }

  // O Admin pede Poppins. No teste a família recebe o Roboto do SDK
  // só para o print ficar legível.
  final poppins = FontLoader('Poppins')
    ..addFont(bytes('Roboto-Regular.ttf'))
    ..addFont(bytes('Roboto-Medium.ttf'))
    ..addFont(bytes('Roboto-Bold.ttf'));
  await poppins.load();
}

Future<void> _shot(WidgetTester tester, String name) async {
  final dir = Directory('/opt/cursor/artifacts')..createSync(recursive: true);
  tester.view.physicalSize = const Size(390, 844);
  await tester.pumpAndSettle();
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

Future<void> _pump(WidgetTester tester, AdminApi api) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1280, 900);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      retry: noAutomaticRetry,
      overrides: [
        adminApiProvider.overrideWithValue(api),
        adminSessionProvider.overrideWith(_ReadySession.new),
      ],
      child: const AdminApp(),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

class _ReadySession extends AdminSessionController {
  @override
  AdminSession build() {
    return const AdminSession(
      phase: AdminPhase.ready,
      name: 'Nícolas',
      email: 'admin@scapematch.exemplo',
    );
  }
}
