import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/home/presentation/home_screen.dart';

import 'support/pump_app.dart';

void main() {
  testWidgets('salva capa, salas e card vertical da Synapse', (tester) async {
    if (Platform.environment['SCAPEMATCH_DEMO_SHOTS'] != '1') {
      return;
    }
    final dir = Directory('/opt/cursor/artifacts')..createSync(recursive: true);
    await tester.runAsync(_loadFonts);

    const phone = Size(390, 844);
    const desk = Size(1440, 1000);
    await pumpScapeMatch(tester, viewport: phone);
    final router = GoRouter.of(tester.element(find.byType(HomeScreen)));

    await tester.tap(find.byKey(AppKeys.citySelector));
    await tester.pumpAndSettle();
    await tapCityOption(tester, 'arapoti');
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(AppKeys.groupSearch), 'Gama');
    await tester.pumpAndSettle();
    final card = find.byKey(AppKeys.groupCard('grp-arapoti-gama'));
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await _paintPhotos(tester);
    await _shot(tester, dir, 'synapse-card-vertical-celular.png', phone);

    tester.view.physicalSize = desk;
    await tester.pumpAndSettle();
    await _paintPhotos(tester);
    await _shot(tester, dir, 'synapse-card-vertical-desktop.png', desk);

    const rooms = <String, String>{
      'room-apt-experimento': 'experimento',
      'room-apt-gama': 'gama-lab',
      'room-sp-izakaya': 'm4tr1x',
      'room-apt-reliquias': 'reliquias',
      'room-apt-sequestro': 'sequestro',
      'room-apt-teerrifier': 'teerrifier',
    };

    for (final viewport in [phone, desk]) {
      final tag = viewport == phone ? 'celular' : 'desktop';
      tester.view.physicalSize = viewport;
      router.go('/casa/arapoti-synapse');
      await tester.pumpAndSettle();
      await _paintPhotos(tester);
      await _shot(tester, dir, 'synapse-capa-casa-$tag.png', viewport);

      for (final entry in rooms.entries) {
        router.go('/salas/${entry.key}');
        await tester.pumpAndSettle();
        await _paintPhotos(tester);
        await _shot(
          tester,
          dir,
          'synapse-sala-${entry.value}-$tag.png',
          viewport,
        );
      }

      router.go('/groups/grp-arapoti-gama');
      await tester.pumpAndSettle();
      await _paintPhotos(tester);
      await _shot(tester, dir, 'synapse-grupo-gama-$tag.png', viewport);
    }

    tester.view.physicalSize = phone;
    router.go('/');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(AppKeys.citySelector));
    await tester.pumpAndSettle();
    await tapCityOption(tester, 'arapoti');
    await tester.pumpAndSettle();
    final roomCard = find.byKey(AppKeys.roomCard('room-apt-experimento'));
    await tester.scrollUntilVisible(
      roomCard,
      400,
      scrollable: verticalScrollable,
    );
    await tester.pumpAndSettle();
    await _paintPhotos(tester);
    await _shot(tester, dir, 'synapse-cards-salas-celular.png', phone);

    tester.view.physicalSize = desk;
    await tester.pumpAndSettle();
    await _paintPhotos(tester);
    await _shot(tester, dir, 'synapse-cards-salas-desktop.png', desk);
  });
}

Future<void> _paintPhotos(WidgetTester tester) async {
  final context = tester.element(find.byType(Scaffold).first);
  final assets = <ImageProvider>[
    for (final image in tester.widgetList<Image>(find.byType(Image)))
      image.image,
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
  const dirs = [
    '/tmp/flutter-install/flutter/bin/cache/artifacts/material_fonts',
    '/home/ubuntu/flutter/bin/cache/artifacts/material_fonts',
  ];
  final dir = dirs.cast<String?>().firstWhere(
    (path) => File('$path/Roboto-Regular.ttf').existsSync(),
    orElse: () => null,
  );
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
