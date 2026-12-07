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
  testWidgets('salva a home e o detalhe da sala parceira', (tester) async {
    if (Platform.environment['SCAPEMATCH_DEMO_SHOTS'] != '1') {
      return;
    }
    final dir = Directory('/opt/cursor/artifacts')..createSync(recursive: true);
    await tester.runAsync(_loadFonts);
    const size = Size(412, 915);
    await pumpScapeMatch(tester, viewport: size);
    expect(find.text('Missão Ninja'), findsWidgets);
    expect(find.text('7 jogadores · mín. 2 · máx. 8'), findsWidgets);
    expect(find.text('Sala: mín. 2 · máx. 8'), findsWidgets);
    final cover = find.descendant(
      of: find.byKey(AppKeys.groupCard(SampleIds.groupCwbCofreAlmost)),
      matching: find.byType(ScapePhoto),
    );
    expect(
      tester.widget<ScapePhoto>(cover).asset,
      contains('missao-ninja.jpg'),
    );
    expect(find.text('10% na primeira reserva'), findsWidgets);
    expect(find.textContaining('2 por 1'), findsNothing);
    expect(find.textContaining('Fábrica'), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(AppKeys.promoCarousel),
      400,
      scrollable: verticalScrollable,
    );
    await tester.pumpAndSettle();
    await _paintPhotos(tester);
    expect(
      tester.getRect(find.byKey(AppKeys.promoCarousel)).bottom,
      lessThanOrEqualTo(size.height),
    );
    await _shot(tester, dir, 'jogador-lista.png', size);

    await tester.scrollUntilVisible(
      find.byKey(AppKeys.newsFeed),
      400,
      scrollable: verticalScrollable,
    );
    await tester.pumpAndSettle();
    final scroll = tester.state<ScrollableState>(verticalScrollable);
    final viewTop = tester.getTopLeft(verticalScrollable).dy;
    final feedTop = tester.getRect(find.byKey(AppKeys.newsFeed)).top;
    final target = scroll.position.pixels + feedTop - viewTop - 8;
    scroll.position.jumpTo(
      target.clamp(
        scroll.position.minScrollExtent,
        scroll.position.maxScrollExtent,
      ),
    );
    await tester.pumpAndSettle();
    await _paintPhotos(tester);
    final newsImage = find.descendant(
      of: find.byKey(AppKeys.newsFeed),
      matching: find.byType(Image),
    );
    final newsAsset = tester
        .widgetList<Image>(newsImage)
        .map((image) => _assetName(image.image))
        .whereType<String>()
        .toList();
    expect(newsAsset, isNotEmpty);
    expect(newsAsset.join(' '), isNot(contains('/logo.')));
    expect(newsAsset, contains('assets/demo/parceiros/puzzle/acerto.jpg'));
    await _shot(
      tester,
      dir,
      'novidades.png',
      size,
      regions: [tester.getRect(newsImage.first)],
    );

    GoRouter.of(tester.element(find.byType(HomeScreen)))
        .go('/sala/${SampleIds.roomCwbCofre}');
    await tester.pumpAndSettle();
    expect(find.text('Ninja Escape Room · Curitiba'), findsOneWidget);
    await _shot(tester, dir, 'jogador-sala.png', size);
  });
}

String? _assetName(ImageProvider provider) {
  if (provider is ResizeImage) return _assetName(provider.imageProvider);
  if (provider is AssetImage) return provider.assetName;
  return null;
}

/// O quadro da foto chega depois do primeiro frame. Sem esta espera o
/// print grava o bloco de cor do [ScapePhoto], não o arquivo.
Future<void> _paintPhotos(WidgetTester tester) async {
  final context = tester.element(find.byType(HomeScreen));
  final assets = <ImageProvider>[
    for (final photo in tester.widgetList<ScapePhoto>(find.byType(ScapePhoto)))
      if (photo.asset.isNotEmpty) AssetImage(photo.asset),
    for (final image in tester.widgetList<Image>(find.byType(Image)))
      image.image,
  ];
  expect(assets, isNotEmpty);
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

/// Fração de pixels com cor de verdade. O bloco de espera é um degradê claro.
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
