import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/arrow_carousel.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/features/catalog/domain/room_category.dart';
import 'package:scapematch/features/catalog/domain/room_listing.dart';
import 'package:scapematch/features/catalog/presentation/room_card.dart';

import 'support/pump_app.dart';

void main() {
  test('a phone row keeps a 40 to 56 px peek and a readable card', () {
    for (final screen in const [320.0, 390.0, 430.0]) {
      final viewport = screen - 32;
      final layout = CarouselLayout.fit(
        viewport: viewport,
        itemCount: 5,
        preferredItemWidth: carouselPreferredItemWidth,
      );
      expect(layout.perView, 1, reason: '$screen');
      expect(layout.peek, inInclusiveRange(40, 56), reason: '$screen');
      expect(
        layout.itemWidth + layout.gap + layout.peek,
        closeTo(viewport, 0.01),
        reason: '$screen',
      );
      expect(layout.itemWidth, greaterThanOrEqualTo(168), reason: '$screen');
      expect(layout.stops, 5, reason: '$screen');
    }
  });

  test('one card, a full column, and a wide row do not peek', () {
    final alone = CarouselLayout.fit(
      viewport: 358,
      itemCount: 1,
      preferredItemWidth: carouselPreferredItemWidth,
    );
    expect(alone.peek, 0);
    expect(alone.itemWidth, 358);

    final column = CarouselLayout.fit(
      viewport: 614,
      itemCount: 4,
      preferredItemWidth: 614,
      peekNext: false,
    );
    expect(column.peek, 0);
    expect(column.itemWidth, 614);

    final wide = CarouselLayout.fit(
      viewport: 1184,
      itemCount: 8,
      preferredItemWidth: carouselPreferredItemWidth,
    );
    expect(wide.perView, greaterThan(1));
    expect(wide.peek, 0);
  });

  testWidgets('home carousels peek the next card at 320, 390 and 430', (
    tester,
  ) async {
    final shots = Directory('/opt/cursor/artifacts/carousel-peek');
    await tester.runAsync(_loadFonts);
    for (final width in const [320.0, 390.0, 430.0]) {
      await pumpScapeMatch(tester, viewport: Size(width, 900));
      for (final id in const ['promos', 'news', 'houses', 'rooms']) {
        await _show(tester, id);
        _expectPeek(tester, id, '$id@$width');
        _expectCopyInside(tester, id);
        if (id == 'rooms') {
          _expectRoomButtons(tester);
          await _expectSnap(tester, id);
          await _expectLastAligns(tester, id);
        }
      }
      if (width == 320 || width == 390) {
        await _show(tester, 'rooms');
        await _paintImages(tester);
        await _shot(tester, shots, 'depois-salas-${width.toInt()}.png');
        await _show(tester, 'houses');
        await _shot(tester, shots, 'depois-casas-${width.toInt()}.png');
        await _show(tester, 'promos');
        await _shot(tester, shots, 'depois-promos-${width.toInt()}.png');
      }
      expect(tester.takeException(), isNull, reason: '$width');
    }
  });

  testWidgets('a long room name stays inside the card from 320 px', (
    tester,
  ) async {
    const name =
        'O Grande Julgamento do Elixir Perdido no Porão do Izakaya Imperial';
    const house = 'Ninja Escape Room de Rebouças e Arredores Distantes';
    final layout = CarouselLayout.fit(
      viewport: 320 - 32,
      itemCount: 4,
      preferredItemWidth: carouselPreferredItemWidth,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: layout.itemWidth,
              child: RoomCard(
                listing: RoomListing(
                  room: EscapeRoom(
                    id: 'room-longa',
                    houseId: 'house-longa',
                    name: name,
                    theme: 'Tema longo de propósito.',
                    category: RoomCategory.mystery,
                    capacity: 8,
                    durationMinutes: 60,
                    difficulty: Difficulty.medium,
                    priceCents: 9000,
                  ),
                  houseId: 'house-longa',
                  houseName: house,
                  cityId: 'cwb',
                  cityName: 'Curitiba',
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);

    final card = tester.getSize(find.byType(Card));
    final title = tester.renderObject<RenderParagraph>(find.text(name));
    final titleWidget = tester.widget<Text>(find.text(name));
    expect(titleWidget.maxLines, 2);
    expect(titleWidget.overflow, TextOverflow.ellipsis);
    expect(title.size.width, lessThanOrEqualTo(card.width - 24 + 0.5));

    final houseText = tester.widget<Text>(find.text(house));
    expect(houseText.maxLines, 1);
    expect(houseText.overflow, TextOverflow.ellipsis);
    final houseBox = tester.renderObject<RenderParagraph>(find.text(house));
    expect(houseBox.size.width, lessThanOrEqualTo(card.width - 24 + 0.5));

    for (final label in const ['Achar grupo', 'Criar grupo']) {
      final button = tester.getSize(find.widgetWithText(FilledButton, label));
      expect(button.height, greaterThanOrEqualTo(44), reason: label);
      expect(button.width, greaterThanOrEqualTo(44), reason: label);
      expect(button.width, lessThanOrEqualTo(card.width - 24 + 0.5));
    }
  });

  testWidgets('desktop rooms stay whole and keep the arrow', (tester) async {
    await pumpScapeMatch(tester, viewport: const Size(1280, 800));
    await _show(tester, 'rooms');
    final view = tester.getRect(_horizontal('rooms'));
    final first = tester.getRect(find.byKey(AppKeys.carouselItem('rooms', 0)));
    final second = tester.getRect(find.byKey(AppKeys.carouselItem('rooms', 1)));
    expect(first.left, closeTo(view.left, 1.5));
    expect(first.right, lessThanOrEqualTo(view.right + 1));
    expect(second.left, greaterThanOrEqualTo(view.left));
    expect(second.right, lessThanOrEqualTo(view.right + 1));
    expect(find.byKey(AppKeys.carouselNext('rooms')), findsOneWidget);

    await _show(tester, 'news');
    final news = tester.getRect(_horizontal('news'));
    final newsCard = tester.getRect(
      find.byKey(AppKeys.carouselItem('news', 0)),
    );
    expect(newsCard.left, closeTo(news.left, 1.5));
    expect(newsCard.right, closeTo(news.right, 1.5));
    final newsNext = find.byKey(AppKeys.carouselItem('news', 1));
    if (newsNext.evaluate().isNotEmpty) {
      expect(
        tester.getRect(newsNext).left,
        greaterThanOrEqualTo(news.right - 1),
      );
    }
    expect(find.byKey(AppKeys.carouselNext('news')), findsOneWidget);
  });
}

void _expectPeek(WidgetTester tester, String id, String reason) {
  final view = tester.getRect(_horizontal(id));
  final current = tester.getRect(find.byKey(AppKeys.carouselItem(id, 0)));
  final next = tester.getRect(find.byKey(AppKeys.carouselItem(id, 1)));
  final peek = view.right - next.left;
  expect(current.left, closeTo(view.left, 1.5), reason: reason);
  expect(current.right, lessThanOrEqualTo(next.left + 0.5), reason: reason);
  expect(next.right, greaterThan(view.right), reason: reason);
  expect(peek, inInclusiveRange(40, 56), reason: reason);
  expect(find.byKey(AppKeys.carouselNext(id)), findsOneWidget, reason: reason);
  final arrow = tester.getSize(find.byKey(AppKeys.carouselNext(id)));
  expect(arrow.width, greaterThanOrEqualTo(44), reason: reason);
  expect(arrow.height, greaterThanOrEqualTo(44), reason: reason);
}

void _expectCopyInside(WidgetTester tester, String id) {
  final item = find.byKey(AppKeys.carouselItem(id, 0));
  final cardWidth = tester.getSize(item).width;
  final texts = find.descendant(of: item, matching: find.byType(Text));
  expect(texts, findsWidgets, reason: id);
  for (final element in texts.evaluate()) {
    final widget = element.widget as Text;
    final render = element.renderObject;
    if (render is! RenderParagraph) {
      continue;
    }
    final label = widget.data ?? widget.textSpan?.toPlainText() ?? '';
    expect(
      render.size.width,
      lessThanOrEqualTo(cardWidth - 8),
      reason: '$id "$label"',
    );
    if (widget.maxLines != null) {
      expect(widget.overflow, TextOverflow.ellipsis, reason: '$id "$label"');
    }
  }
}

void _expectRoomButtons(WidgetTester tester) {
  final item = find.byKey(AppKeys.carouselItem('rooms', 0));
  final card = tester.getSize(item);
  for (final label in const ['Achar grupo', 'Criar grupo']) {
    final button = tester.getSize(
      find.descendant(
        of: item,
        matching: find.widgetWithText(FilledButton, label),
      ),
    );
    expect(button.height, greaterThanOrEqualTo(44), reason: label);
    expect(button.width, greaterThanOrEqualTo(44), reason: label);
    expect(button.width, lessThanOrEqualTo(card.width));
  }
}

Future<void> _expectSnap(WidgetTester tester, String id) async {
  final scrollable = _horizontal(id);
  final scroll = tester.state<ScrollableState>(scrollable).position;
  final before = tester.getRect(find.byKey(AppKeys.carouselItem(id, 0)));
  final second = tester.getRect(find.byKey(AppKeys.carouselItem(id, 1)));
  final stride = second.left - before.left;
  final next = find.byKey(AppKeys.carouselNext(id));
  await tester.ensureVisible(next);
  await tester.tap(next);
  await tester.pumpAndSettle();
  final view = tester.getRect(scrollable);
  final moved = tester.getRect(find.byKey(AppKeys.carouselItem(id, 1)));
  expect(moved.left, closeTo(view.left, 2), reason: id);
  expect(moved.right, lessThanOrEqualTo(view.right + 1), reason: id);
  expect(scroll.pixels, closeTo(stride, 1.5), reason: id);
  final third = find.byKey(AppKeys.carouselItem(id, 2));
  if (third.evaluate().isNotEmpty) {
    final peek = view.right - tester.getRect(third).left;
    expect(peek, inInclusiveRange(40, 56), reason: id);
  }
}

Future<void> _expectLastAligns(WidgetTester tester, String id) async {
  final scrollable = _horizontal(id);
  final scroll = tester.state<ScrollableState>(scrollable).position;
  final layout = CarouselLayout.fit(
    viewport: scroll.viewportDimension,
    itemCount: 8,
    preferredItemWidth: carouselPreferredItemWidth,
  );
  final stride = layout.stride;
  scroll.jumpTo(scroll.maxScrollExtent);
  await tester.pumpAndSettle();
  final index = (scroll.pixels / stride).round();
  final view = tester.getRect(scrollable);
  final last = tester.getRect(find.byKey(AppKeys.carouselItem(id, index)));
  expect(scroll.pixels % stride, lessThan(1.5), reason: id);
  expect(last.left, closeTo(view.left, 2), reason: id);
  expect(last.right, lessThanOrEqualTo(view.right + 1), reason: id);
  expect(find.byKey(AppKeys.carouselNext(id)), findsNothing, reason: id);
}

Finder _horizontal(String id) {
  return find.descendant(
    of: find.byKey(AppKeys.carouselFrame(id)),
    matching: find.byWidgetPredicate(
      (widget) => widget is Scrollable && widget.axis == Axis.horizontal,
    ),
  );
}

Future<void> _show(WidgetTester tester, String id) async {
  await tester.scrollUntilVisible(
    find.byKey(AppKeys.carouselFrame(id)),
    500,
    scrollable: verticalScrollable,
  );
  await tester.pumpAndSettle();
  final scrollable = _horizontal(id);
  tester.state<ScrollableState>(scrollable).position.jumpTo(0);
  await tester.pumpAndSettle();
}

Future<void> _paintImages(WidgetTester tester) async {
  final context = tester.element(find.byType(Scaffold).first);
  final assets = <AssetImage>[
    for (final image in tester.widgetList<Image>(find.byType(Image)))
      if (image.image is AssetImage) image.image as AssetImage,
  ];
  if (assets.isEmpty) {
    return;
  }
  await tester.runAsync(() async {
    for (final asset in assets) {
      await precacheImage(asset, context);
    }
  });
  await tester.pump();
}

Future<void> _shot(WidgetTester tester, Directory dir, String name) async {
  try {
    dir.createSync(recursive: true);
  } catch (_) {
    return;
  }
  await tester.pump();
  final view = tester.binding.renderViews.first;
  // ignore: invalid_use_of_protected_member
  final layer = view.layer;
  final image = await tester.runAsync(
    () =>
        (layer! as OffsetLayer).toImage(Offset.zero & view.size, pixelRatio: 1),
  );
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

Future<void> _loadFonts() async {
  const candidates = [
    '/home/ubuntu/flutter/bin/cache/artifacts/material_fonts',
    '/opt/flutter/bin/cache/artifacts/material_fonts',
  ];
  final dir = candidates.cast<String?>().firstWhere(
    (path) => File('$path/Roboto-Regular.ttf').existsSync(),
    orElse: () => null,
  );
  if (dir == null) {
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
