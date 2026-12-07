import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/scape_photo.dart';
import 'package:scapematch/features/home/presentation/home_screen.dart';

import 'support/pump_app.dart';

void main() {
  testWidgets('salva o perfil da Ninja e o toque a partir do cartão', (
    tester,
  ) async {
    if (Platform.environment['SCAPEMATCH_DEMO_SHOTS'] != '1') {
      return;
    }
    final dir = Directory('/opt/cursor/artifacts')..createSync(recursive: true);
    await tester.runAsync(_loadFonts);

    const phone = Size(390, 844);
    await pumpScapeMatch(tester, viewport: phone);
    final router = GoRouter.of(tester.element(find.byType(HomeScreen)));
    router.go('/casa/${SampleIds.houseCwbRuaXv}');
    await tester.pumpAndSettle();
    expect(find.text('Ninja Escape Room'), findsOneWidget);
    expect(find.text('Curitiba · Rebouças'), findsOneWidget);
    await _paintPhotos(tester);
    await _shot(tester, dir, 'casa-ninja-390.png', phone);

    const desk = Size(1440, 1000);
    tester.view.physicalSize = desk;
    await tester.pumpAndSettle();
    await _paintPhotos(tester);
    await _shot(tester, dir, 'casa-ninja-1440.png', desk);

    tester.view.physicalSize = phone;
    router.go('/');
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(AppKeys.groupSearch), 'Missão');
    await tester.pumpAndSettle();
    final card = find.byKey(AppKeys.groupCard(SampleIds.groupCwbCofreAlmost));
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await _paintPhotos(tester);
    await _shot(tester, dir, 'toque-cartao-antes.png', phone);

    await tester.tap(
      find.byKey(
        AppKeys.houseLink(
          'grupo-${SampleIds.groupCwbCofreAlmost}',
          SampleIds.houseCwbRuaXv,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Rua 24 de Maio, 1025'), findsOneWidget);
    await _paintPhotos(tester);
    final cover = find.descendant(
      of: find.byKey(AppKeys.houseProfile),
      matching: find.byType(ScapePhoto),
    );
    await _shot(
      tester,
      dir,
      'toque-cartao-casa.png',
      phone,
      regions: [tester.getRect(cover.first)],
    );
  });
}

Future<void> _paintPhotos(WidgetTester tester) async {
  final context = tester.element(find.byType(Scaffold).first);
  final assets = <AssetImage>[
    for (final photo in tester.widgetList<ScapePhoto>(find.byType(ScapePhoto)))
      if (photo.asset.isNotEmpty) AssetImage(photo.asset),
  ];
  if (assets.isEmpty) return;
  await tester.runAsync(() async {
    for (final asset in assets) {
      await precacheImage(asset, context);
    }
  });
  await tester.pump();
}

Future<void> _shot(
  WidgetTester tester,
  Directory dir,
  String name,
  Size expected, {
  List<Rect> regions = const [],
}) async {
  await tester.pump();
  final view = tester.binding.renderViews.first;
  // ignore: invalid_use_of_protected_member
  final layer = view.layer;
  final image = await tester.runAsync(
    () =>
        (layer! as OffsetLayer).toImage(Offset.zero & view.size, pixelRatio: 1),
  );
  expect(image!.width, expected.width.round(), reason: name);
  if (regions.isNotEmpty) {
    final raw = await tester.runAsync(
      () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
    );
    for (final region in regions) {
      expect(
        _saturated(raw!, image.width, image.height, region),
        greaterThan(0.08),
        reason: name,
      );
    }
  }
  final bytes = await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.png),
  );
  File('${dir.path}/$name').writeAsBytesSync(bytes!.buffer.asUint8List());
  image.dispose();
}

Future<void> _loadFonts() async {
  const dir = '/home/ubuntu/flutter/bin/cache/artifacts/material_fonts';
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

double _saturated(ByteData raw, int width, int height, Rect region) {
  final left = region.left.floor().clamp(0, width - 1);
  final top = region.top.floor().clamp(0, height - 1);
  final right = region.right.ceil().clamp(left + 1, width);
  final bottom = region.bottom.ceil().clamp(top + 1, height);
  var seen = 0;
  var saturated = 0;
  for (var y = top; y < bottom; y += 2) {
    for (var x = left; x < right; x += 2) {
      final index = (y * width + x) * 4;
      final r = raw.getUint8(index);
      final g = raw.getUint8(index + 1);
      final b = raw.getUint8(index + 2);
      final hi = r > g ? (r > b ? r : b) : (g > b ? g : b);
      final lo = r < g ? (r < b ? r : b) : (g < b ? g : b);
      final spread = hi - lo;
      seen += 1;
      if (spread > 35) {
        saturated += 1;
      }
    }
  }
  return seen == 0 ? 0 : saturated / seen;
}
