import 'dart:io';
import 'dart:ui' as ui;

import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_house_data_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(_loadFonts);

  testWidgets('a casa escolhe o regime e se emite a nota pelo valor total', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 980);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    VenueTaxRegistration? saved;
    await tester.pumpWidget(
      MaterialApp(
        theme: _shotTheme(),
        home: Scaffold(
          body: PartnerHouseDataScreen(
            houseName: 'Ninja Escape',
            initial: defaultVenueTaxRegistration,
            onSave: (registration) async {
              saved = registration;
            },
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('partner-dados-casa')), findsOneWidget);
    expect(find.text('Ninja Escape'), findsOneWidget);
    expect(find.text('Não informado'), findsWidgets);
    expect(
      find.textContaining('não emite nota'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('partner-regime-simples_hibrido')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('partner-emite-nota-total')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await _shot(tester, '01-parceiro-dados-da-casa');

    await tester.tap(find.byKey(const Key('partner-salvar-regime')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(saved?.regime, TaxRegime.simplesHibrido);
    expect(saved?.emitsFullOperationInvoice, isTrue);
    expect(find.text('Regime salvo nesta sessão.'), findsOneWidget);
  });
}

ThemeData _shotTheme() {
  final theme = buildAppTheme(Brightness.light);
  return theme.copyWith(
    textTheme: theme.textTheme.apply(fontFamily: 'Roboto'),
    primaryTextTheme: theme.primaryTextTheme.apply(fontFamily: 'Roboto'),
  );
}

Future<void> _loadFonts() async {
  final dir = _fontDir();
  if (dir == null) return;
  Future<ByteData> bytes(String name) async {
    final data = File('$dir/$name').readAsBytesSync();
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

Future<void> _shot(WidgetTester tester, String name) async {
  await tester.pump();
  final boundary =
      tester.renderObject(find.byType(RepaintBoundary).first)
          as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('/opt/cursor/artifacts/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}
