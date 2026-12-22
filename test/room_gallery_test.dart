import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/scape_photo.dart';
import 'package:scapematch/features/catalog/presentation/room_detail_screen.dart';
import 'package:scapematch/providers/repositories.dart';

import 'support/pump_app.dart';
import 'support/sample_clock.dart';

const _photo =
    'assets/demo/parceiros/verticais/ninja-missao-ninja-vertical.jpg';
const _cardPhoto = 'assets/demo/parceiros/ninja/missao-ninja-horizontal.jpg';

void main() {
  _roomHouseGallery();
  testWidgets('the room detail shows the published photo', (tester) async {
    await pumpScapeMatch(tester);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    GoRouter.of(tester.element(find.byType(Scaffold).first))
        .go('/sala/${SampleIds.roomCwbCofre}');
    await tester.pumpAndSettle();

    expect(find.byType(RoomDetailScreen), findsOneWidget);
    expect(find.text('Missão Ninja'), findsOneWidget);
    expect(_heroAsset(tester), _photo);
    expect(find.byKey(AppKeys.roomGalleryPhoto(1)), findsNothing);

    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpAndSettle();
    expect(_heroAsset(tester), _photo);
    expect(find.byKey(AppKeys.roomGalleryPhoto(1)), findsNothing);

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(_heroAsset(tester), _photo);
    expect(tester.takeException(), isNull);
  });
}

const _urlA =
    'https://x.supabase.co/storage/v1/object/sign/room-photos/a.jpg?token=t';
const _urlB =
    'https://x.supabase.co/storage/v1/object/sign/room-photos/b.jpg?token=t';

void _roomHouseGallery() {
  testWidgets('the room detail shows the photos the house uploaded', (
    tester,
  ) async {
    final database = loadSampleDatabase();
    final room = database.roomById(SampleIds.roomCwbCofre)!;
    database.replaceRoom(room.copyWith(photoUrls: [_urlA, _urlB]));
    await pumpScapeMatch(
      tester,
      overrides: [fakeDatabaseProvider.overrideWithValue(database)],
    );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    GoRouter.of(
      tester.element(find.byType(Scaffold).first),
    ).go('/sala/${SampleIds.roomCwbCofre}');
    await tester.pumpAndSettle();

    final hero = tester.widget<ScapePhoto>(
      find.descendant(
        of: find.byKey(AppKeys.roomHero),
        matching: find.byType(ScapePhoto),
      ),
    );
    expect(hero.url, _urlA);
    final strip = find.descendant(
      of: find.byKey(AppKeys.roomGallery),
      matching: find.byType(ScapePhoto),
    );
    expect(
      [for (final photo in tester.widgetList<ScapePhoto>(strip)) photo.url],
      [_urlA, _urlB],
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the group page shows the house photos on the cover and gallery', (
    tester,
  ) async {
    final database = loadSampleDatabase();
    final index = database.groups.indexWhere(
      (group) => group.id == SampleIds.groupCwbCofreAlmost,
    );
    database.groups[index] = database.groups[index].copyWith(
      photoUrls: [_urlA, _urlB],
    );
    await pumpScapeMatch(
      tester,
      overrides: [fakeDatabaseProvider.overrideWithValue(database)],
    );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    GoRouter.of(
      tester.element(find.byType(Scaffold).first),
    ).go('/groups/${SampleIds.groupCwbCofreAlmost}');
    await tester.pumpAndSettle();

    final cover = tester.widget<ScapePhoto>(
      find.descendant(
        of: find.byKey(AppKeys.groupCover),
        matching: find.byType(ScapePhoto),
      ),
    );
    expect(cover.url, _urlA);
    await tester.scrollUntilVisible(
      find.byKey(AppKeys.groupRoomGallery),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    final gallery = find.descendant(
      of: find.byKey(AppKeys.groupRoomGallery),
      matching: find.byType(ScapePhoto),
    );
    final shots = tester.widgetList<ScapePhoto>(gallery).toList();
    expect([for (final photo in shots) photo.url], [_urlA, _urlB, '']);
    expect([for (final photo in shots) photo.asset], ['', '', _cardPhoto]);
    expect(tester.takeException(), isNull);
  });
}

String _heroAsset(WidgetTester tester) {
  return tester
      .widget<ScapePhoto>(
        find.descendant(
          of: find.byKey(AppKeys.roomHero),
          matching: find.byType(ScapePhoto),
        ),
      )
      .asset;
}
