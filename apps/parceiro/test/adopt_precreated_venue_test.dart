import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/retry.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch_parceiro/features/partner/data/venue_adoption_client.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_account.dart';
import 'package:scapematch_parceiro/features/partner/domain/venue_adoption.dart';
import 'package:scapematch_parceiro/features/partner/domain/venue_catalog.dart';
import 'package:scapematch_parceiro/features/partner/domain/venue_draft.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_existing_venue.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_house_start.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_session.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

void main() {
  setUpAll(() async {
    const candidates = [
      '/opt/flutter/bin/cache/artifacts/material_fonts',
      '/home/ubuntu/sdk/flutter/bin/cache/artifacts/material_fonts',
      '/home/ubuntu/flutter/bin/cache/artifacts/material_fonts',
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

  setUp(() {
    scapeUsesLiveBackend = false;
  });

  test('a lista abre com as casas, antes de digitar', () {
    final listed = listedHouses(partnerCatalogSample, '');
    expect(
      listed.map((house) => house.id),
      containsAll(['minos', 'ninja', 'puzzle']),
    );
    expect(
      listedHouses(
        partnerCatalogSample,
        'mi',
      ).map((house) => house.id).toList(),
      ['minos'],
    );
  });

  testWidgets('escolher uma casa da lista e apertar OK', (tester) async {
    final adoption = _MemoryAdoption(
      result: const AdoptionResult(
        outcome: 'adopted',
        venueId: 'minos',
        name: 'Minos Escape Room',
        place: 'Curitiba/PR',
        status: 'approved',
        pendingAdmin: false,
      ),
    );
    await _pump(tester, adoption, const Size(400, 1100));
    expect(find.byKey(PartnerKeys.partnerVenueName), findsNothing);
    expect(find.text('Minos Escape Room'), findsOneWidget);
    expect(find.text('Ninja Escape'), findsOneWidget);
    await _shot(tester, '01-lista-casas');
    expect(
      find.text(PartnerMessages.houseListNew, skipOffstage: false),
      findsOneWidget,
    );

    await tester.enterText(find.byKey(PartnerKeys.catalogSearch), 'minos');
    await tester.pumpAndSettle();
    expect(find.text('Minos Escape Room'), findsOneWidget);
    expect(find.text('Ninja Escape'), findsNothing);
    await _shot(tester, '02-busca-casa');

    await tester.tap(find.byKey(PartnerKeys.catalogHit('minos')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(PartnerMessages.houseConfirmTitle));
    expect(find.text(PartnerMessages.houseConfirmTitle), findsOneWidget);
    await _shot(tester, '03-casa-selecionada');

    await _fill(tester, _houseFields);
    await tester.ensureVisible(find.text(PartnerMessages.houseTerms));
    await tester.tap(find.text(PartnerMessages.houseTerms));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(PartnerKeys.partnerHouseOk));
    await _shot(tester, '04-ok-prosseguir');
    await tester.tap(find.byKey(PartnerKeys.partnerHouseOk));
    await tester.pumpAndSettle();

    expect(adoption.sends, 1);
    expect(find.text('m***@minos.example'), findsOneWidget);
    expect(find.text(PartnerMessages.houseCodeResend), findsOneWidget);
    expect(find.text(PartnerMessages.houseCodeNoAccess), findsOneWidget);
    await tester.enterText(find.byType(TextField), '482193');
    await tester.pumpAndSettle();
    await _shot(tester, '05-codigo-email');
    await tester.tap(find.byKey(PartnerKeys.partnerAdoptConfirm));
    await tester.pumpAndSettle();

    expect(adoption.adopts, 1);
    expect(adoption.lastCode, '482193');
    expect(adoption.lastVenueId, 'minos');
    expect(find.text(PartnerMessages.houseSuccessYours), findsOneWidget);
    expect(find.textContaining('continua publicada'), findsOneWidget);
    await _shot(tester, '06-sucesso-lista');
  });

  testWidgets('casa nova reconhece a ficha e o OK não abre outra', (
    tester,
  ) async {
    final adoption = _MemoryAdoption(
      found: const ExistingVenue(
        id: 'minos',
        name: 'Minos Escape Room',
        place: 'Curitiba/PR',
        relation: 'free',
        status: 'approved',
      ),
      result: const AdoptionResult(
        outcome: 'adopted',
        venueId: 'minos',
        name: 'Minos Escape Room',
        place: 'Curitiba/PR',
        status: 'approved',
        pendingAdmin: false,
      ),
    );
    await _pump(tester, adoption, const Size(400, 900));
    final newHouse = find.byKey(
      PartnerKeys.partnerNewHouse,
      skipOffstage: false,
    );
    await _reveal(tester, newHouse);
    await tester.tap(newHouse);
    await tester.pumpAndSettle();
    expect(find.byKey(PartnerKeys.partnerVenueName), findsOneWidget);
    await tester.ensureVisible(find.byKey(PartnerKeys.partnerVenueName));
    await _shot(tester, '07-formulario-casa-nova');

    await tester.enterText(
      find.byKey(PartnerKeys.partnerVenueName),
      'Minos Escape Room',
    );
    await _fill(tester, _newHouseFields);
    final document = find.byKey(
      PartnerKeys.partnerVenueDocument,
      skipOffstage: false,
    );
    await _reveal(tester, document);
    await tester.enterText(document, '19000000000191');
    final terms = find.text(PartnerMessages.houseTerms, skipOffstage: false);
    await _reveal(tester, terms);
    await tester.tap(terms);
    await tester.pumpAndSettle();
    final submit = find.byKey(
      PartnerKeys.partnerVenueSubmit,
      skipOffstage: false,
    );
    await _reveal(tester, submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();

    expect(find.text(PartnerMessages.houseExistingTitle), findsOneWidget);
    expect(find.text(PartnerMessages.submitAnyway), findsNothing);
    final existingOk = find.byKey(
      PartnerKeys.partnerExistingOk,
      skipOffstage: false,
    );
    await _reveal(tester, existingOk);
    await _shot(tester, '08-aviso-casa-existente');
    await tester.tap(existingOk);
    await tester.pumpAndSettle();
    expect(find.text('m***@minos.example'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '482193');
    await tester.pumpAndSettle();
    await _shot(tester, '09-codigo-casa-nova');
    await tester.tap(find.byKey(PartnerKeys.partnerAdoptConfirm));
    await tester.pumpAndSettle();

    expect(adoption.finds, 1);
    expect(adoption.sends, 1);
    expect(adoption.adopts, 1);
    expect(adoption.lastCode, '482193');
    expect(adoption.lastVenueId, 'minos');
    expect(find.text(PartnerMessages.houseSuccessYours), findsOneWidget);
    await _shot(tester, '10-sucesso-casa-nova');
  });

  testWidgets('sucesso pendente e pedido ao Admin ficam explícitos', (
    tester,
  ) async {
    await _pumpSuccess(
      tester,
      const AdoptionResult(
        outcome: 'adopted',
        venueId: 'oca',
        name: 'Casa Oca',
        place: 'Curitiba/PR',
        status: 'pending',
        pendingAdmin: true,
      ),
    );
    expect(find.text(PartnerMessages.houseSuccessPending), findsOneWidget);
    expect(find.textContaining('Não deu erro'), findsOneWidget);
    await _shot(tester, '11-sucesso-ainda-pendente');

    await _pumpSuccess(
      tester,
      const AdoptionResult(
        outcome: 'admin',
        venueId: 'outra',
        name: 'Casa Com Dono',
        place: 'Curitiba/PR',
        status: 'approved',
        pendingAdmin: true,
      ),
    );
    expect(find.text(PartnerMessages.houseSuccessAdmin), findsOneWidget);
    expect(find.textContaining('Não deu erro'), findsOneWidget);
    await _shot(tester, '12-pedido-ao-admin');
  });
}

const _houseFields = <String, String>{
  'Bairro': 'Centro',
  'Rua': 'Rua Nova',
  'Número': '10',
  'CEP': '80010000',
  'Telefone': '41988880001',
  'CNPJ': '19000000000191',
  'Renda mensal (R\$)': '8000',
};

const _newHouseFields = <String, String>{
  'Bairro': 'Centro',
  'Rua': 'Rua Nova',
  'Número': '10',
  'CEP': '80010000',
  'Telefone': '41988880001',
  'Renda mensal (R\$)': '8000',
};

Finder _labeled(String label) {
  return find.byWidgetPredicate(
    (widget) => widget is TextField && widget.decoration?.labelText == label,
    skipOffstage: false,
  );
}

/// A lista só monta o que está perto da tela. Rola até o widget existir.
Future<void> _reveal(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 30; i++) {
    if (finder.evaluate().isNotEmpty) {
      await tester.ensureVisible(finder);
      await tester.pump();
      return;
    }
    await tester.drag(find.byType(ListView).last, const Offset(0, -320));
    await tester.pump();
  }
  fail('não achei o widget na lista');
}

Future<void> _fill(WidgetTester tester, Map<String, String> fields) async {
  for (final entry in fields.entries) {
    final field = _labeled(entry.key);
    await _reveal(tester, field);
    await tester.enterText(field, entry.value);
    await tester.pump();
  }
}

Future<void> _pump(
  WidgetTester tester,
  _MemoryAdoption adoption,
  Size size,
) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      retry: noAutomaticRetry,
      overrides: [
        partnerSessionProvider.overrideWith(_OpenSession.new),
        venueAdoptionProvider.overrideWithValue(adoption),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        home: const PartnerHouseStart(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpSuccess(WidgetTester tester, AdoptionResult result) async {
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(Brightness.light),
      home: Scaffold(
        backgroundColor: housePaper,
        body: SafeArea(
          child: HouseAdoptSuccess(result: result, onContinue: () {}),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _OpenSession extends PartnerSessionController {
  @override
  PartnerAccount? build() {
    return const PartnerAccount(
      email: 'matheus@minos.example',
      houseId: '',
      houseName: '',
      userId: 'user-1',
      venueStatus: null,
    );
  }
}

class _MemoryAdoption implements VenueAdoption {
  _MemoryAdoption({required this.result, this.found});

  final AdoptionResult result;
  final ExistingVenue? found;
  var finds = 0;
  var sends = 0;
  var adopts = 0;
  String? lastVenueId;
  String? lastCode;

  @override
  Future<ExistingVenue?> find(VenueDraft draft) async {
    finds += 1;
    final name = draft.name.toLowerCase();
    if (found != null && name.contains('minos')) return found;
    return null;
  }

  @override
  Future<AdoptCodeChallenge> sendCode({required String venueId}) async {
    sends += 1;
    lastVenueId = venueId;
    return const AdoptCodeChallenge(
      status: 'otp',
      maskedEmail: 'm***@minos.example',
    );
  }

  @override
  Future<AdoptionResult> adopt({
    required VenueDraft draft,
    String? venueId,
    String? code,
  }) async {
    adopts += 1;
    lastVenueId = venueId;
    lastCode = code;
    if (code != '482193') {
      throw const AdoptionFailure('Código incorreto ou vencido.');
    }
    return result;
  }

  @override
  Future<AdoptionResult> declineEmail({required String venueId}) async {
    return AdoptionResult(
      outcome: 'admin',
      venueId: venueId,
      name: result.name,
      place: result.place,
      status: 'approved',
      pendingAdmin: true,
    );
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  final dir = Directory('/opt/cursor/artifacts');
  if (!dir.existsSync() &&
      Platform.environment['SCAPEMATCH_PARTNER_SHOTS'] != '1') {
    return;
  }
  dir.createSync(recursive: true);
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
