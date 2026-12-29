import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/scape_photo.dart';
import 'package:scapematch/features/groups/data/fake_group_repository.dart';
import 'package:scapematch/features/map/domain/nearby_group.dart';
import 'package:scapematch/features/map/presentation/group_pin_sheet.dart';
import 'package:scapematch/providers/repositories.dart';

import 'support/pump_app.dart';
import 'support/sample_clock.dart';

const _full = 'assets/demo/parceiros/verticais/ninja-missao-ninja-vertical.jpg';
const _signed =
    'https://x.supabase.co/storage/v1/object/sign/room-photos/ninja-antiga.jpg?token=t';

void main() {
  testWidgets('salva o pino e o detalhe misto da Missão Ninja', (tester) async {
    if (Platform.environment['SCAPEMATCH_GROUP_SHOTS'] != '1') {
      return;
    }
    final dir = Directory('/opt/cursor/artifacts/ninja-fotos')
      ..createSync(recursive: true);
    await tester.runAsync(_loadFonts);
    const size = Size(390, 844);

    final database = loadSampleDatabase();
    final index = database.groups.indexWhere(
      (group) => group.id == SampleIds.groupCwbCofreAlmost,
    );
    final mixed = database.groups[index].copyWith(
      photoPaths: const [_full, _signed],
      photoAssets: const [_full],
      photoUrls: const [_signed],
      coverAsset: 'assets/demo/parceiros/ninja/missao-ninja-horizontal.jpg',
    );
    database.groups[index] = mixed;
    final house = database.houseById(mixed.houseId)!;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Brightness.light),
        home: Scaffold(
          body: GroupPinSheet(
            item: NearbyGroup(group: mixed, house: house, distanceKm: 1),
            now: sampleNow,
            scrollController: ScrollController(),
            onOpen: () {},
          ),
        ),
      ),
    );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
    await _waitForPhotos(tester);
    await _shot(tester, dir, 'missao-pino-390.png', size);

    final clock = FixedClock(sampleNow);
    await pumpScapeMatch(
      tester,
      viewport: size,
      overrides: [
        clockProvider.overrideWithValue(clock),
        fakeDatabaseProvider.overrideWithValue(database),
        groupRepositoryProvider.overrideWithValue(
          FakeGroupRepository(database, clock: clock, latency: Duration.zero),
        ),
      ],
    );
    await tester.enterText(find.byKey(AppKeys.groupSearch), 'Missão');
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(AppKeys.groupCard(SampleIds.groupCwbCofreAlmost)),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(AppKeys.groupRoomGallery),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await _waitForPhotos(tester);
    await _shot(tester, dir, 'missao-grupo-390.png', size);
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
