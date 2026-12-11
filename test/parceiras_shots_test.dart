import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/data/fake_database.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/cities/data/selected_city_store.dart';
import 'package:scapematch/features/cities/presentation/selected_city_controller.dart';
import 'package:scapematch/providers/repositories.dart';

import 'support/pump_app.dart';
import 'support/sample_clock.dart';

void main() {
  final enabled = Platform.environment['SCAPEMATCH_PARTNER_SHOTS'] == '1';
  const viewport = Size(390, 844);

  testWidgets('antes: Curitiba só com a Ninja', (tester) async {
    if (!enabled) return;
    await tester.runAsync(_loadFonts);
    final dir = Directory('/opt/cursor/artifacts')..createSync(recursive: true);
    final base = loadSampleDatabase();
    await pumpScapeMatch(
      tester,
      viewport: viewport,
      overrides: [
        clockProvider.overrideWithValue(FixedClock(sampleNow)),
        fakeDatabaseProvider.overrideWithValue(_onlyPaying(base)),
      ],
    );
    await _align(tester, find.byKey(AppKeys.housesSection));
    expect(find.text('Ninja Escape Room'), findsWidgets);
    expect(find.text('Minos Escape Room'), findsNothing);
    await _shot(tester, dir, 'antes-curitiba-390.png', viewport);
  });

  testWidgets('depois: Curitiba com Ninja, Minos e Puzzle', (tester) async {
    if (!enabled) return;
    await tester.runAsync(_loadFonts);
    final dir = Directory('/opt/cursor/artifacts')..createSync(recursive: true);
    await pumpScapeMatch(
      tester,
      viewport: viewport,
      overrides: [
        clockProvider.overrideWithValue(FixedClock(sampleNow)),
        fakeDatabaseProvider.overrideWithValue(
          _closedExceptNinja(loadSampleDatabase()),
        ),
      ],
    );
    await _align(tester, find.byKey(AppKeys.housesSection));
    expect(find.text('Ninja Escape Room'), findsWidgets);
    expect(find.text(reservasEmBreveLabel), findsWidgets);
    await _shot(tester, dir, 'depois-curitiba-390.png', viewport);
  });

  testWidgets('depois: Londrina com a Fábrica e o perfil', (tester) async {
    if (!enabled) return;
    await tester.runAsync(_loadFonts);
    final dir = Directory('/opt/cursor/artifacts')..createSync(recursive: true);
    await pumpScapeMatch(
      tester,
      viewport: viewport,
      overrides: [
        clockProvider.overrideWithValue(FixedClock(sampleNow)),
        selectedCityStoreProvider.overrideWithValue(
          SelectedCityStore(savedCityId: 'londrina'),
        ),
        fakeDatabaseProvider.overrideWithValue(
          _closedExceptNinja(loadSampleDatabase()),
        ),
      ],
    );
    await _align(tester, find.byKey(AppKeys.housesSection));
    expect(find.text('Fábrica Escape Room'), findsWidgets);
    await _shot(tester, dir, 'depois-londrina-390.png', viewport);
    await tester.tap(find.byKey(AppKeys.houseCard('londrina-fabrica')));
    await tester.pumpAndSettle();
    expect(find.text(reservasEmBreveLabel), findsWidgets);
    await _shot(tester, dir, 'depois-perfil-reservas-390.png', viewport);
  });
}

FakeDatabase _onlyPaying(FakeDatabase base) {
  final paying = [
    for (final house in base.houses)
      if (house.receivesPayments && house.name == 'Ninja Escape Room') house,
  ];
  final ids = paying.map((house) => house.id).toSet();
  return FakeDatabase(
    cities: base.cities,
    houses: paying,
    rooms: [
      for (final room in base.rooms)
        if (ids.contains(room.houseId)) room,
    ],
    slots: base.slots,
    groups: [
      for (final group in base.groups)
        if (ids.contains(group.houseId)) group,
    ],
  );
}

FakeDatabase _closedExceptNinja(FakeDatabase base) {
  return FakeDatabase(
    cities: base.cities,
    houses: [
      for (final house in base.houses)
        house.copyWith(
          receivesPayments: house.name == 'Ninja Escape Room',
          financeReady: house.name == 'Ninja Escape Room',
        ),
    ],
    rooms: base.rooms,
    slots: base.slots,
    groups: base.groups,
  );
}

Future<void> _loadFonts() async {
  const dir = '/home/ubuntu/sdk/flutter/bin/cache/artifacts/material_fonts';
  if (!File('$dir/Roboto-Regular.ttf').existsSync()) return;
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

Future<void> _align(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(target, 400, scrollable: verticalScrollable);
  await tester.pumpAndSettle();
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
