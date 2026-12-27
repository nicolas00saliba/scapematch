import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/ui/app_keys.dart';

import 'support/pump_app.dart';

/// Prints da Home e de Criar grupo. Sem ESCAPEMATCH_FILTER_SHOTS o teste não grava.
void main() {
  testWidgets('prints dos filtros de grupo', (tester) async {
    final out = Platform.environment['ESCAPEMATCH_FILTER_SHOTS'];
    if (out == null || out.isEmpty) return;
    final dir = Directory(out)..createSync(recursive: true);
    await tester.runAsync(_loadFonts);

    await _home(tester, dir, const Size(390, 844), 'filtros-home-celular.png');
  });

  testWidgets('prints de criar grupo no celular', (tester) async {
    final out = Platform.environment['ESCAPEMATCH_FILTER_SHOTS'];
    if (out == null || out.isEmpty) return;
    final dir = Directory(out)..createSync(recursive: true);
    await tester.runAsync(_loadFonts);
    await _create(tester, dir, const Size(390, 844), 'filtros-criar-celular.png');
  });

  testWidgets('prints da home no computador', (tester) async {
    final out = Platform.environment['ESCAPEMATCH_FILTER_SHOTS'];
    if (out == null || out.isEmpty) return;
    final dir = Directory(out)..createSync(recursive: true);
    await tester.runAsync(_loadFonts);
    await _home(
      tester,
      dir,
      const Size(1280, 800),
      'filtros-home-computador.png',
    );
  });

  testWidgets('prints de criar grupo no computador', (tester) async {
    final out = Platform.environment['ESCAPEMATCH_FILTER_SHOTS'];
    if (out == null || out.isEmpty) return;
    final dir = Directory(out)..createSync(recursive: true);
    await tester.runAsync(_loadFonts);
    await _create(
      tester,
      dir,
      const Size(1280, 800),
      'filtros-criar-computador.png',
    );
  });
}

Future<void> _loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'] ?? '';
  final dir = '$root/bin/cache/artifacts/material_fonts';
  if (!File('$dir/Roboto-Regular.ttf').existsSync()) return;
  Future<ByteData> bytes(String name) async {
    final data = File('$dir/$name').readAsBytesSync();
    return ByteData.view(data.buffer);
  }
  final loader = FontLoader('Roboto')
    ..addFont(bytes('Roboto-Regular.ttf'))
    ..addFont(bytes('Roboto-Medium.ttf'))
    ..addFont(bytes('Roboto-Bold.ttf'));
  await loader.load();
  final icons = FontLoader('MaterialIcons')
    ..addFont(bytes('MaterialIcons-Regular.otf'));
  await icons.load();
}

Future<void> _home(
  WidgetTester tester,
  Directory dir,
  Size size,
  String name,
) async {
  await pumpScapeMatch(tester, viewport: size);
  await tester.pumpAndSettle();
  await _save(tester, dir, name);
}

Future<void> _create(
  WidgetTester tester,
  Directory dir,
  Size size,
  String name,
) async {
  await pumpScapeMatch(tester, viewport: size);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Criar grupo').first);
  await tester.pumpAndSettle();
  final filters = find.byKey(AppKeys.entryFilters);
  await tester.scrollUntilVisible(
    filters,
    240,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(filters);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Quem pode entrar'));
  await tester.pumpAndSettle();
  await tester.drag(find.byType(Scrollable).first, const Offset(0, -420));
  await tester.pumpAndSettle();
  await _save(tester, dir, name);
}

Future<void> _save(WidgetTester tester, Directory dir, String name) async {
  final view = tester.binding.renderViews.first;
  // ignore: invalid_use_of_protected_member
  final layer = view.layer! as OffsetLayer;
  final image = await tester.runAsync(
    () => layer.toImage(Offset.zero & view.size, pixelRatio: 1),
  );
  final bytes = await tester.runAsync(
    () => image!.toByteData(format: ui.ImageByteFormat.png),
  );
  File('${dir.path}/$name').writeAsBytesSync(bytes!.buffer.asUint8List());
}
