import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/retry.dart';
import 'package:scapematch_admin/admin_api.dart';
import 'package:scapematch_admin/admin_app.dart';
import 'package:scapematch_admin/admin_session.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final poppins = File('assets/fonts/Poppins-Medium.ttf');
    if (poppins.existsSync()) {
      final data = ByteData.sublistView(poppins.readAsBytesSync());
      final loader = FontLoader('Poppins')
        ..addFont(Future<ByteData>.value(data));
      await loader.load();
    }
    final icons = _fontDir();
    if (icons == null) return;
    final iconBytes = File('$icons/MaterialIcons-Regular.otf').readAsBytesSync();
    final iconData = ByteData.sublistView(iconBytes);
    final iconLoader = FontLoader('MaterialIcons')
      ..addFont(Future<ByteData>.value(iconData));
    await iconLoader.load();
  });

  testWidgets('o alerta e o informe mensal cabem no Admin', (tester) async {
    tester.view.physicalSize = const Size(1440, 1180);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        retry: noAutomaticRetry,
        overrides: [
          adminApiProvider.overrideWithValue(MemoryAdminApi()),
          adminSessionProvider.overrideWith(_Ready.new),
        ],
        child: const AdminApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.text('Fiscal'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const Key('admin-fiscal')), findsOneWidget);
    expect(find.byKey(const Key('admin-fiscal-casa-casa-joao')), findsOneWidget);
    expect(find.textContaining('Regime CPF'), findsOneWidget);
    expect(find.textContaining('Sem CNPJ e sem dados fiscais'), findsOneWidget);
    expect(find.textContaining('Sem emissão'), findsOneWidget);
    expect(
      find.textContaining('ainda não foi publicado'),
      findsOneWidget,
    );
    await _shot(tester, '02-admin-alerta-fiscal');

    await _pick(tester, 'admin-informe-mes', 'Dezembro');
    await _pick(tester, 'admin-informe-ano', '2026');
    await tester.ensureVisible(find.byKey(const Key('admin-informe-linha-0')));
    await tester.pump();
    expect(find.textContaining('12.345.678/0001-90'), findsOneWidget);
    expect(find.textContaining('comissão'), findsWidgets);
    await _shot(tester, '03-admin-informe-mensal');

    await tester.ensureVisible(find.byKey(const Key('admin-informe-csv')));
    await tester.tap(find.byKey(const Key('admin-informe-csv')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('informe-intermediacao-2026-12.csv'), findsOneWidget);
    ScaffoldMessenger.of(
      tester.element(find.byType(Scaffold).first),
    ).hideCurrentSnackBar();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.text('Casas').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Ninja Escape'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.ensureVisible(find.byKey(const Key('admin-casa-regime')));
    await tester.pump();
    expect(find.textContaining('Simples com ISS por fora'), findsOneWidget);
    expect(
      find.textContaining('Emite a nota pelo valor total da operação.'),
      findsOneWidget,
    );
    await _shot(tester, '04-admin-casa-regime');
  });
}

Future<void> _pick(WidgetTester tester, String key, String label) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.tap(find.byKey(Key(key)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(find.text(label).last);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

class _Ready extends AdminSessionController {
  @override
  AdminSession build() {
    return const AdminSession(
      phase: AdminPhase.ready,
      name: 'Nícolas',
      email: 'admin@scapematch.exemplo',
    );
  }
}

String? _fontDir() {
  var dir = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 8; i++) {
    final candidate = '${dir.path}/artifacts/material_fonts';
    if (File('$candidate/MaterialIcons-Regular.otf').existsSync()) {
      return candidate;
    }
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
