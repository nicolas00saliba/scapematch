import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/retry.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/features/account/data/account_data_rights.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_snapshot.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_home_screen.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

void main() {
  testWidgets('a demonstração não oferece a exportação da conta', (
    tester,
  ) async {
    expect(scapeUsesLiveBackend, isFalse);
    await _pump(tester, const Size(1280, 800));
    expect(find.byKey(PartnerKeys.partnerMyData), findsNothing);
    expect(find.text('Meus dados'), findsNothing);
  });

  testWidgets('a conta real vê e baixa os próprios dados', (tester) async {
    await tester.runAsync(_loadFonts);
    final previous = scapeUsesLiveBackend;
    scapeUsesLiveBackend = true;
    addTearDown(() => scapeUsesLiveBackend = previous);
    final rights = _Rights();
    await _pump(
      tester,
      const Size(1280, 800),
      overrides: [accountDataRightsProvider.overrideWithValue(rights)],
    );
    expect(tester.takeException(), isNull);
    expect(find.byKey(PartnerKeys.partnerMyData), findsOneWidget);
    expect(find.text('Meus dados'), findsOneWidget);
    await _capture(
      tester,
      find.byType(PartnerHome),
      'parceiro-meus-dados-barra',
    );

    await tester.tap(find.byKey(PartnerKeys.partnerMyData));
    await tester.pumpAndSettle();
    expect(find.text('Ver meus dados'), findsOneWidget);
    expect(rights.calls, 0);

    await tester.tap(find.byKey(PartnerKeys.partnerMyDataView));
    await tester.pumpAndSettle();
    expect(rights.calls, 1);
    expect(find.text('Baixar arquivo (JSON)'), findsOneWidget);
    expect(find.textContaining('•••.•••.•••-25'), findsOneWidget);
    expect(find.textContaining('52998224725'), findsNothing);
    await _capture(
      tester,
      find.byKey(PartnerKeys.partnerMyDataDialog),
      'parceiro-meus-dados',
    );

    await tester.tap(find.byKey(PartnerKeys.partnerMyDataSave));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Este aparelho não salva arquivo daqui. Abra o app pelo navegador para baixar.',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('no celular o atalho cabe na barra', (tester) async {
    final previous = scapeUsesLiveBackend;
    scapeUsesLiveBackend = true;
    addTearDown(() => scapeUsesLiveBackend = previous);
    await _pump(tester, const Size(390, 844));
    expect(tester.takeException(), isNull);
    expect(find.byKey(PartnerKeys.partnerMyData), findsOneWidget);
    expect(find.byTooltip('Meus dados'), findsOneWidget);
  });

  testWidgets('falha do servidor avisa sem arquivo', (tester) async {
    final previous = scapeUsesLiveBackend;
    scapeUsesLiveBackend = true;
    addTearDown(() => scapeUsesLiveBackend = previous);
    await _pump(
      tester,
      const Size(1280, 800),
      overrides: [
        accountDataRightsProvider.overrideWithValue(_Rights(fails: true)),
      ],
    );
    await tester.tap(find.byKey(PartnerKeys.partnerMyData));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(PartnerKeys.partnerMyDataView));
    await tester.pumpAndSettle();
    expect(
      find.text('Não deu para buscar agora. Tente de novo em instantes.'),
      findsOneWidget,
    );
    expect(find.byKey(PartnerKeys.partnerMyDataSave), findsNothing);
  });
}

class _Rights implements AccountDataRights {
  _Rights({this.fails = false});

  final bool fails;
  var calls = 0;

  @override
  Future<String> exportJson() async {
    calls += 1;
    if (fails) throw const AccountDataUnavailable();
    return const JsonEncoder.withIndent('  ').convert({
      'account': {'email': 'casa@exemplo.invalid', 'cpf': '52998224725'},
    });
  }

  @override
  Future<void> deleteAccount() async {}
}

Future<void> _pump(
  WidgetTester tester,
  Size size, {
  List<Override> overrides = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      retry: noAutomaticRetry,
      overrides: overrides,
      child: MaterialApp(
        theme: _shotTheme(),
        locale: const Locale('pt', 'BR'),
        supportedLocales: const [Locale('pt', 'BR')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: PartnerHome(snapshot: _snapshot()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

PartnerSnapshot _snapshot() {
  return PartnerSnapshot(
    house: const EscapeHouse(
      id: 'casa-1',
      cityId: 'curitiba',
      name: 'Casa do Teste',
      neighborhood: 'Centro',
      latitude: -25.4,
      longitude: -49.2,
      receivesPayments: true,
    ),
    now: DateTime(2026, 11, 12, 12),
    grossCents: 0,
    commissionCents: 0,
    netCents: 0,
    reservedCents: 0,
    lines: const [],
    moneyByGroup: const {},
    groups: const [],
    rooms: const [],
    slotsByRoom: const {},
    absenceCounts: const {},
    absenceMarks: const {},
    standings: const {},
    invoices: const [],
    fiscal: demoHouseFiscal,
  );
}

ThemeData _shotTheme() {
  final theme = buildAppTheme(Brightness.light);
  return theme.copyWith(
    textTheme: theme.textTheme.apply(fontFamily: 'Roboto'),
    primaryTextTheme: theme.primaryTextTheme.apply(fontFamily: 'Roboto'),
  );
}

Future<void> _loadFonts() async {
  final root = _fontDir();
  if (root == null) return;
  Future<ByteData> bytes(String name) async {
    final data = File('$root/$name').readAsBytesSync();
    return ByteData.view(Uint8List.fromList(data).buffer);
  }

  final roboto = FontLoader('Roboto')
    ..addFont(bytes('Roboto-Regular.ttf'))
    ..addFont(bytes('Roboto-Medium.ttf'))
    ..addFont(bytes('Roboto-Bold.ttf'));
  final icons = FontLoader('MaterialIcons')
    ..addFont(bytes('MaterialIcons-Regular.otf'));
  await roboto.load();
  await icons.load();
}

String? _fontDir() {
  var dir = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 8; i++) {
    final candidate = '${dir.path}/artifacts/material_fonts';
    if (File('$candidate/Roboto-Regular.ttf').existsSync()) return candidate;
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  return null;
}

Future<void> _capture(WidgetTester tester, Finder finder, String name) async {
  final dir = Directory('/opt/cursor/artifacts')..createSync(recursive: true);
  await tester.pumpAndSettle();
  final boundary = _boundaryOf(tester.element(finder));
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 1));
  if (image == null) return;
  final bytes = await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.png),
  );
  if (bytes == null) return;
  File('${dir.path}/$name.png').writeAsBytesSync(bytes.buffer.asUint8List());
}

RenderRepaintBoundary _boundaryOf(Element element) {
  final render = element.renderObject;
  if (render is RenderRepaintBoundary) return render;
  RenderRepaintBoundary? found;
  element.visitAncestorElements((ancestor) {
    final object = ancestor.renderObject;
    if (object is RenderRepaintBoundary && object.size.height > 80) {
      found = object;
      return false;
    }
    return true;
  });
  return found!;
}
