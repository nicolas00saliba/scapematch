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

import 'support/pump_app.dart';

void main() {
  testWidgets('salva o perfil das salas da Ninja e a foto em tela cheia', (
    tester,
  ) async {
    if (Platform.environment['SCAPEMATCH_NINJA_SHOTS'] != '1') {
      return;
    }
    final dir = Directory('/opt/cursor/artifacts/ninja-fotos')
      ..createSync(recursive: true);
    await tester.runAsync(_loadFonts);

    const rooms = [
      ('room-cwb-lab', 'sayonara'),
      (SampleIds.roomCwbCaldeira, 'yakuza'),
      (SampleIds.roomCwbCofre, 'missao'),
    ];
    for (final size in const [Size(390, 844), Size(1280, 800)]) {
      for (final room in rooms) {
        await pumpScapeMatch(tester, viewport: size);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        GoRouter.of(tester.element(find.byType(Scaffold).first))
            .go('/sala/${room.$1}');
        await tester.pumpAndSettle();
        await _waitForPhotos(tester);
        final tag = size.width < 960 ? '390' : '1280';
        await _shot(tester, dir, '${room.$2}-$tag.png', size);
      }
    }

    const phone = Size(390, 844);
    await pumpScapeMatch(tester, viewport: phone);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = phone;
    await tester.pumpAndSettle();
    GoRouter.of(tester.element(find.byType(Scaffold).first))
        .go('/sala/${SampleIds.roomCwbCofre}');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(AppKeys.roomGalleryPhoto(0)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(AppKeys.roomGalleryPhoto(0)));
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.roomPhotoViewer), findsOneWidget);
    await _waitForPhotos(tester);
    await _shot(tester, dir, 'missao-tela-cheia-390.png', phone);
  });
}

Future<void> _waitForPhotos(WidgetTester tester) async {
  final context = tester.element(find.byType(Scaffold).first);
  final assets = <AssetImage>[
    for (final photo in tester.widgetList<ScapePhoto>(find.byType(ScapePhoto)))
      if (photo.asset.isNotEmpty) AssetImage(photo.asset),
  ];
  await tester.runAsync(() async {
    for (final asset in assets) {
      await precacheImage(asset, context);
    }
  });
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

Future<void> _loadFonts() async {
  final poppins = await rootBundle.load('assets/fonts/Poppins-Medium.ttf');
  final loader = FontLoader('Poppins')..addFont(Future.value(poppins));
  await loader.load();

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
  expect(layer, isA<OffsetLayer>(), reason: name);
  final image = await tester.runAsync(
    () =>
        (layer! as OffsetLayer).toImage(Offset.zero & view.size, pixelRatio: 1),
  );
  expect(image!.width, expected.width.round(), reason: name);
  expect(image.height, expected.height.round(), reason: name);
  final bytes = await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.png),
  );
  File('${dir.path}/$name').writeAsBytesSync(bytes!.buffer.asUint8List());
  image.dispose();
}
