import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/ui/app_keys.dart';

import 'support/pump_app.dart';

/// Prints do botão Filtros e do painel. Sem ESCAPEMATCH_FILTER_SHOTS não grava.
void main() {
  testWidgets('prints do botão e do painel no celular', (tester) async {
    final dir = _shotDir();
    if (dir == null) return;
    await tester.runAsync(_loadFonts);
    await _shots(tester, dir, const Size(390, 844), 'celular');
  });

  testWidgets('prints do botão e do painel no computador', (tester) async {
    final dir = _shotDir();
    if (dir == null) return;
    await tester.runAsync(_loadFonts);
    await _shots(tester, dir, const Size(1280, 800), 'computador');
  });
}

Directory? _shotDir() {
  final out = Platform.environment['ESCAPEMATCH_FILTER_SHOTS'];
  if (out == null || out.isEmpty) return null;
  return Directory(out)..createSync(recursive: true);
}

Future<void> _shots(
  WidgetTester tester,
  Directory dir,
  Size size,
  String suffix,
) async {
  await pumpScapeMatch(tester, viewport: size);
  await tester.pumpAndSettle();
  final scrollable = tester.state<ScrollableState>(verticalScrollable);
  scrollable.position.jumpTo(0);
  await tester.pumpAndSettle();
  await _save(tester, dir, 'filtros-botao-$suffix.png');
  await tester.tap(find.byKey(AppKeys.groupSearchFilters));
  await tester.pumpAndSettle();
  await _save(tester, dir, 'filtros-painel-$suffix.png');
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
