import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/scape_photo.dart';
import 'package:scapematch/features/groups/data/fake_group_repository.dart';
import 'package:scapematch/features/groups/data/supabase_group_repository.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/presentation/group_detail_screen.dart';
import 'package:scapematch/features/groups/presentation/group_room_photos.dart';
import 'package:scapematch/features/groups/presentation/my_group_card.dart';
import 'package:scapematch/features/map/domain/nearby_group.dart';
import 'package:scapematch/features/map/presentation/group_pin_sheet.dart';
import 'package:scapematch/providers/repositories.dart';

import 'support/pump_app.dart';
import 'support/sample_clock.dart';

const _full = 'assets/demo/parceiros/verticais/ninja-missao-ninja-vertical.jpg';
const _crop = 'assets/demo/parceiros/ninja/missao-ninja-horizontal.jpg';
const _signed =
    'https://x.supabase.co/storage/v1/object/sign/room-photos/ninja-antiga.jpg?token=t';

void main() {
  test('a ordem mista fica em photoPaths e a capa segue o sort_order', () {
    final mixed = groupRoomPhotoFields(const [_full, _signed]);
    expect(mixed.photoPaths, [_full, _signed]);
    expect(mixed.photoAssets, [_full]);
    expect(mixed.photoUrls, [_signed]);
    expect(mixed.coverAsset, _crop);

    final group = _missao(photoPaths: const [_full, _signed]);
    expect(group.coverUrl, isEmpty);
    expect(groupCoverAsset(group), _crop);
    expect(groupRoomPhotos(group), [
      (asset: _crop, url: ''),
      (asset: '', url: _signed),
    ]);
    expect(myGroupRoomPhoto(group), _crop);
  });

  test('sala só com URL ou só com asset continua na mesma capa', () {
    final uploaded = groupRoomPhotoFields(const [_signed]);
    expect(uploaded.photoPaths, [_signed]);
    expect(uploaded.coverAsset, isEmpty);
    final urlGroup = _missao(
      photoPaths: const [_signed],
      photoUrls: const [_signed],
    );
    expect(urlGroup.coverUrl, _signed);
    expect(groupRoomPhotos(urlGroup), [(asset: '', url: _signed)]);

    final local = groupRoomPhotoFields(const [_full]);
    expect(local.photoPaths, [_full]);
    expect(local.coverAsset, _crop);
    final assetGroup = _missao(
      photoPaths: const [_full],
      photoAssets: const [_full],
      coverAsset: _crop,
    );
    expect(assetGroup.coverUrl, isEmpty);
    expect(groupRoomPhotos(assetGroup), [(asset: _crop, url: '')]);
  });

  testWidgets('o pino do mapa mostra a foto do André antes da URL antiga', (
    tester,
  ) async {
    final group = _missao(photoPaths: const [_full, _signed]);
    final house = loadSampleDatabase().houseById(group.houseId)!;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Brightness.light),
        home: Scaffold(
          body: GroupPinSheet(
            item: NearbyGroup(group: group, house: house, distanceKm: 1),
            now: sampleNow,
            scrollController: ScrollController(),
            onOpen: () {},
          ),
        ),
      ),
    );
    final photos = tester
        .widgetList<ScapePhoto>(find.byType(ScapePhoto))
        .toList();
    expect(photos.first.asset, _crop);
    expect(photos.first.url, isEmpty);
    expect(photos.last.url, _signed);
  });

  testWidgets('a faixa do grupo mostra a foto do André antes da URL antiga', (
    tester,
  ) async {
    await _openMissao(tester, _missao(photoPaths: const [_full, _signed]));
    final gallery = tester
        .widgetList<ScapePhoto>(
          find.descendant(
            of: find.byKey(AppKeys.groupRoomGallery),
            matching: find.byType(ScapePhoto),
          ),
        )
        .toList();
    expect(gallery.first.asset, _crop);
    expect(gallery.first.url, isEmpty);
    expect(gallery.last.url, _signed);
  });

  testWidgets('pino e faixa só com URL mostram a foto da casa', (tester) async {
    final group = _missao(
      photoPaths: const [_signed],
      photoUrls: const [_signed],
    );
    final house = loadSampleDatabase().houseById(group.houseId)!;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Brightness.light),
        home: Scaffold(
          body: GroupPinSheet(
            item: NearbyGroup(group: group, house: house, distanceKm: 1),
            now: sampleNow,
            scrollController: ScrollController(),
            onOpen: () {},
          ),
        ),
      ),
    );
    expect(
      tester.widget<ScapePhoto>(find.byType(ScapePhoto).first).url,
      _signed,
    );

    await _openMissao(tester, group);
    final gallery = tester.widgetList<ScapePhoto>(
      find.descendant(
        of: find.byKey(AppKeys.groupRoomGallery),
        matching: find.byType(ScapePhoto),
      ),
    );
    expect(gallery.first.url, _signed);
  });

  testWidgets('pino e faixa só com asset mostram o corte horizontal', (
    tester,
  ) async {
    final group = _missao(
      photoPaths: const [_full],
      photoAssets: const [_full],
      coverAsset: _crop,
    );
    final house = loadSampleDatabase().houseById(group.houseId)!;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Brightness.light),
        home: Scaffold(
          body: GroupPinSheet(
            item: NearbyGroup(group: group, house: house, distanceKm: 1),
            now: sampleNow,
            scrollController: ScrollController(),
            onOpen: () {},
          ),
        ),
      ),
    );
    final pin = tester.widget<ScapePhoto>(find.byType(ScapePhoto).first);
    expect(pin.asset, _crop);
    expect(pin.url, isEmpty);

    await _openMissao(tester, group);
    final gallery = tester.widgetList<ScapePhoto>(
      find.descendant(
        of: find.byKey(AppKeys.groupRoomGallery),
        matching: find.byType(ScapePhoto),
      ),
    );
    expect(gallery.first.asset, _crop);
    expect(gallery.first.url, isEmpty);
  });
}

Future<void> _openMissao(WidgetTester tester, Group group) async {
  final clock = FixedClock(sampleNow);
  final database = loadSampleDatabase();
  final index = database.groups.indexWhere(
    (item) => item.id == SampleIds.groupCwbCofreAlmost,
  );
  database.groups[index] = group;
  await pumpScapeMatch(
    tester,
    viewport: const Size(390, 844),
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
  expect(find.byType(GroupDetailScreen), findsOneWidget);
}

Group _missao({
  List<String> photoPaths = const [],
  List<String> photoAssets = const [],
  List<String> photoUrls = const [],
  String coverAsset = '',
}) {
  final database = loadSampleDatabase();
  final base = database.groups.firstWhere(
    (group) => group.id == SampleIds.groupCwbCofreAlmost,
  );
  return base.copyWith(
    coverAsset: coverAsset,
    photoAssets: photoAssets,
    photoUrls: photoUrls,
    photoPaths: photoPaths,
  );
}
