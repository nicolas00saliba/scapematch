import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/providers/repositories.dart';

import 'support/house_without_rooms.dart';
import 'support/pump_app.dart';
import 'support/sample_clock.dart';

void main() {
  testWidgets('salva a home com a seção Casas', (tester) async {
    if (Platform.environment['SCAPEMATCH_DEMO_SHOTS'] != '1') {
      return;
    }
    final dir = Directory('/opt/cursor/artifacts')..createSync(recursive: true);
    await tester.runAsync(_loadFonts);

    await pumpScapeMatch(
      tester,
      viewport: const Size(390, 844),
      overrides: [
        clockProvider.overrideWithValue(FixedClock(sampleNow)),
        fakeDatabaseProvider.overrideWithValue(threeCuritibaHouses()),
      ],
    );
    await _paintLogos(tester);
    await _align(tester, find.byKey(AppKeys.housesSection));
    await _paintLogos(tester);
    expect(find.text('Sem salas ainda'), findsWidgets);
    expect(find.text('Ateliê Portão'), findsWidgets);
    await _shot(tester, dir, 'home-casas-390.png', const Size(390, 844));

    await tester.tap(find.byKey(AppKeys.carouselNext('houses')));
    await tester.pumpAndSettle();
    await _paintLogos(tester);
    expect(find.text('Minos Escape Room'), findsWidgets);
    await _shot(tester, dir, 'home-casas-logo-390.png', const Size(390, 844));

    // A coluna do celular chega a 560 px. Ali cabem dois cartões:
    // a casa sem sala e uma casa com logo.
    tester.view.physicalSize = const Size(640, 1100);
    await tester.pumpAndSettle();
    final horizontal = find.descendant(
      of: find.byKey(AppKeys.carouselFrame('houses')),
      matching: find.byWidgetPredicate(
        (widget) => widget is Scrollable && widget.axis == Axis.horizontal,
      ),
    );
    tester.state<ScrollableState>(horizontal).position.jumpTo(0);
    await tester.pumpAndSettle();
    await _align(tester, find.byKey(AppKeys.housesSection));
    await _paintLogos(tester);
    expect(find.text('Ateliê Portão'), findsWidgets);
    expect(find.text('Sem salas ainda'), findsWidgets);
    expect(find.text('Minos Escape Room'), findsWidgets);
    await _shot(tester, dir, 'home-casas-640.png', const Size(640, 1100));

    // No site a coluna abre e as três casas cabem na mesma faixa.
    tester.view.physicalSize = const Size(1280, 900);
    await tester.pumpAndSettle();
    tester.state<ScrollableState>(horizontal).position.jumpTo(0);
    await tester.pumpAndSettle();
    await _align(tester, find.byKey(AppKeys.housesSection));
    await _paintLogos(tester);
    expect(find.text('Ninja Escape Room'), findsWidgets);
    await _shot(tester, dir, 'home-casas-1280.png', const Size(1280, 900));
  });
}

Future<void> _align(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(target, 400, scrollable: verticalScrollable);
  await tester.pumpAndSettle();
  final scroll = tester.state<ScrollableState>(verticalScrollable);
  final viewTop = tester.getTopLeft(verticalScrollable).dy;
  final top = tester.getRect(target).top;
  final jump = scroll.position.pixels + top - viewTop - 8;
  scroll.position.jumpTo(
    jump.clamp(
      scroll.position.minScrollExtent,
      scroll.position.maxScrollExtent,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _paintLogos(WidgetTester tester) async {
  final context = tester.element(find.byType(Scaffold).first);
  final assets = <AssetImage>[
    for (final image in tester.widgetList<Image>(find.byType(Image)))
      if (image.image is AssetImage) image.image as AssetImage,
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
  Size expected,
) async {
  await tester.pump();
  final view = tester.binding.renderViews.first;
  // ignore: invalid_use_of_protected_member
  final layer = view.layer;
  final image = await tester.runAsync(
    () =>
        (layer! as OffsetLayer).toImage(Offset.zero & view.size, pixelRatio: 1),
  );
  expect(image!.width, expected.width.round(), reason: name);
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
