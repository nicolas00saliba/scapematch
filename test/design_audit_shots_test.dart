import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/account/presentation/account_screen.dart';

import 'support/pump_app.dart';

/// Prints locais da demonstração, sem produção. Só roda com
/// SCAPEMATCH_AUDIT_SHOTS=antes ou depois.
void main() {
  testWidgets('salva Home, Conta deslogada e o cartão de Escape Points', (
    tester,
  ) async {
    final label = Platform.environment['SCAPEMATCH_AUDIT_SHOTS'];
    if (label != 'antes' && label != 'depois') {
      return;
    }
    final dir = Directory('/opt/cursor/artifacts/prints/app-$label')
      ..createSync(recursive: true);
    await tester.runAsync(_loadFonts);

    for (final size in const [Size(390, 844), Size(1440, 900)]) {
      final width = size.width.toInt();
      await _pump(tester, size);
      expect(tester.takeException(), isNull);
      await _capture(tester, dir, 'home-$width.png');

      await _showPoints(tester, 'Escape Points');
      expect(find.text('Escape Points'), findsWidgets);
      expect(tester.takeException(), isNull);
      await _capture(tester, dir, 'escape-points-$width.png');
      await _captureCard(tester, dir, 'escape-points-card-$width.png');

      await _signOut(tester);
      expect(tester.takeException(), isNull);
      await _capture(tester, dir, 'conta-$width.png');
    }
  });
}

Future<void> _pump(WidgetTester tester, Size size) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  await pumpScapeMatch(tester, viewport: size);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  await tester.pumpAndSettle();
}

Future<void> _showPoints(WidgetTester tester, String label) async {
  final promo = find.byKey(AppKeys.promoCarousel);
  await tester.scrollUntilVisible(promo, 400, scrollable: verticalScrollable);
  await tester.pumpAndSettle();
  final scrollable = find.descendant(
    of: find.byKey(AppKeys.carouselFrame('promos')),
    matching: find.byWidgetPredicate(
      (widget) => widget is Scrollable && widget.axis == Axis.horizontal,
    ),
  );
  final position = tester.state<ScrollableState>(scrollable).position;
  for (var step = 0; step < 4; step++) {
    if (find.text(label).hitTestable().evaluate().isNotEmpty) {
      return;
    }
    final next = find.byKey(AppKeys.carouselNext('promos'));
    if (next.hitTestable().evaluate().isNotEmpty) {
      await tester.tap(next);
      await tester.pumpAndSettle();
      continue;
    }
    if (!position.hasContentDimensions ||
        position.pixels >= position.maxScrollExtent - 1) {
      break;
    }
    position.jumpTo(
      (position.pixels + position.viewportDimension * 0.7)
          .clamp(0.0, position.maxScrollExtent)
          .toDouble(),
    );
    await tester.pumpAndSettle();
  }
}

Future<void> _signOut(WidgetTester tester) async {
  final tab = find.byKey(AppKeys.accountTab);
  expect(tab, findsOneWidget);
  await tester.tap(tab);
  await tester.pumpAndSettle();
  final signOut = find.text('Sair da conta');
  final scrollable = find.descendant(
    of: find.byType(AccountScreen),
    matching: find.byWidgetPredicate(
      (widget) => widget is Scrollable && widget.axis == Axis.vertical,
    ),
  );
  expect(scrollable, findsOneWidget);
  await tester.scrollUntilVisible(signOut, 200, scrollable: scrollable);
  await tester.pumpAndSettle();
  final view = tester.view.physicalSize.height / tester.view.devicePixelRatio;
  if (tester.getCenter(signOut).dy > view - 120) {
    final position = tester.state<ScrollableState>(scrollable).position;
    position.jumpTo(
      (position.pixels + 160).clamp(0, position.maxScrollExtent).toDouble(),
    );
    await tester.pumpAndSettle();
  }
  await tester.tap(signOut);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(AppKeys.dialogConfirm));
  await tester.pumpAndSettle();
}

Future<void> _capture(WidgetTester tester, Directory dir, String name) async {
  await tester.pumpAndSettle();
  final boundary = _outerBoundary(tester.element(find.byType(Scaffold).first));
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 1));
  if (image == null) {
    return;
  }
  final bytes = await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.png),
  );
  image.dispose();
  if (bytes == null) {
    return;
  }
  File('${dir.path}/$name').writeAsBytesSync(bytes.buffer.asUint8List());
}

Future<void> _captureCard(
  WidgetTester tester,
  Directory dir,
  String name,
) async {
  final anchor = find.text('Escape Points').hitTestable();
  await tester.ensureVisible(anchor);
  await tester.pumpAndSettle();
  final boundary = _outerBoundary(tester.element(anchor));
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
  if (image == null) {
    return;
  }
  final bytes = await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.png),
  );
  image.dispose();
  if (bytes == null) {
    return;
  }
  File('${dir.path}/$name').writeAsBytesSync(bytes.buffer.asUint8List());
}

RenderRepaintBoundary _outerBoundary(Element element) {
  RenderRepaintBoundary? best;
  var bestArea = 0.0;
  element.visitAncestorElements((ancestor) {
    final render = ancestor.renderObject;
    if (render is RenderRepaintBoundary && render.hasSize) {
      final area = render.size.width * render.size.height;
      if (area > bestArea && render.size.height > 80) {
        best = render;
        bestArea = area;
      }
    }
    return true;
  });
  expect(best, isNotNull);
  return best!;
}

Future<void> _loadFonts() async {
  const dir = '/home/ubuntu/sdk/flutter/bin/cache/artifacts/material_fonts';
  if (!File('$dir/Roboto-Regular.ttf').existsSync()) {
    return;
  }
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
