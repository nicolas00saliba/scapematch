import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/ui/media_placeholder.dart';
import 'package:scapematch/core/ui/scape_photo.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/features/catalog/domain/house_listing.dart';
import 'package:scapematch/features/catalog/domain/room_category.dart';
import 'package:scapematch/features/catalog/domain/room_listing.dart';
import 'package:scapematch/features/catalog/presentation/room_card.dart';
import 'package:scapematch/features/catalog/presentation/room_labels.dart';
import 'package:scapematch/features/groups/presentation/group_card.dart';
import 'package:scapematch/features/groups/presentation/group_room_photos.dart';
import 'package:scapematch/features/map/domain/nearby_group.dart';
import 'package:scapematch/features/map/presentation/group_pin_sheet.dart';
import 'package:scapematch/features/map/presentation/map_pin.dart';

import 'support/fixed_groups.dart';
import 'support/sample_clock.dart';

const _cover =
    'https://x.supabase.co/storage/v1/object/sign/room-photos/a.jpg?token=t';
const _second =
    'https://x.supabase.co/storage/v1/object/sign/room-photos/b.jpg?token=t';

EscapeRoom _room({List<String> photoUrls = const []}) {
  return EscapeRoom(
    id: 'sala',
    houseId: 'casa',
    name: 'Missão',
    theme: 'Uma história curta.',
    category: RoomCategory.adventure,
    capacity: 6,
    durationMinutes: 60,
    difficulty: Difficulty.medium,
    priceCents: 9000,
    photoUrls: photoUrls,
  );
}

Widget _app(Widget child) {
  return MaterialApp(
    theme: buildAppTheme(Brightness.light),
    home: Scaffold(
      body: Center(child: SizedBox(width: 340, child: child)),
    ),
  );
}

ImageProvider _provider(WidgetTester tester) {
  return tester.widget<Image>(find.byType(Image).first).image;
}

void main() {
  testWidgets('ScapePhoto loads the house photo from its URL', (tester) async {
    await tester.pumpWidget(
      _app(const SizedBox(height: 120, child: ScapePhoto(url: _cover))),
    );
    final provider = _provider(tester);
    expect(provider, isA<NetworkImage>());
    expect((provider as NetworkImage).url, _cover);
  });

  testWidgets('ScapePhoto never loads a URL that is not https', (tester) async {
    await tester.pumpWidget(
      _app(
        const SizedBox(
          height: 120,
          child: ScapePhoto(url: 'http://x.test/a.jpg'),
        ),
      ),
    );
    expect(find.byType(MediaPlaceholder), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('a photo that fails to load shows the placeholder', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(const SizedBox(height: 120, child: ScapePhoto(url: _cover))),
    );
    // O teste bloqueia a rede, então a URL falha.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    await tester.pump();
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is MediaPlaceholder &&
            widget.kind == MediaPlaceholderKind.room,
      ),
      findsWidgets,
    );
  });

  testWidgets('a failed URL without a theme image leaves the color block', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(const SizedBox(height: 120, child: ScapePhoto(url: _cover))),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Image && widget.image is AssetImage,
      ),
      findsNothing,
    );
    expect(find.byType(MediaPlaceholder), findsWidgets);
  });

  testWidgets('the room card shows the house photo, not the theme image', (
    tester,
  ) async {
    final room = _room(photoUrls: [_cover, _second]);
    await tester.pumpWidget(
      _app(
        RoomCard(
          listing: RoomListing(
            room: room,
            houseId: 'casa',
            houseName: 'Casa',
            cityId: 'cwb',
            cityName: 'Curitiba',
          ),
        ),
      ),
    );
    final photo = tester.widget<ScapePhoto>(find.byType(ScapePhoto));
    expect(photo.url, _cover);
    expect(photo.asset, roomCoverAsset(room));
    expect(_provider(tester), isA<NetworkImage>());
  });

  testWidgets('without a house photo the room card shows the placeholder', (
    tester,
  ) async {
    final room = _room();
    await tester.pumpWidget(
      _app(
        RoomCard(
          listing: RoomListing(
            room: room,
            houseId: 'casa',
            houseName: 'Casa',
            cityId: 'cwb',
            cityName: 'Curitiba',
          ),
        ),
      ),
    );
    final photo = tester.widget<ScapePhoto>(find.byType(ScapePhoto));
    expect(photo.url, isEmpty);
    expect(photo.asset, isEmpty);
    expect(roomCoverAsset(room), isEmpty);
    expect(find.byType(MediaPlaceholder), findsWidgets);
  });

  test('the house cover never takes a room photo', () {
    const house = EscapeHouse(
      id: 'casa',
      cityId: 'cwb',
      name: 'Minos Escape Room',
      neighborhood: 'Centro',
      latitude: 0,
      longitude: 0,
    );
    expect(houseCoverUrlOf(house), isEmpty);
    expect(houseCoverAssetOf(house), isEmpty);
  });

  testWidgets('the group card and the map pin use the room photo', (
    tester,
  ) async {
    final base = curitibaSampleGroups().first;
    final group = base.copyWith(photoUrls: [_cover, _second]);
    expect(group.coverUrl, _cover);
    expect(base.coverUrl, isEmpty);
    await tester.pumpWidget(
      _app(GroupCard(group: group, onTap: () {}, now: sampleNow)),
    );
    final card = tester.widget<ScapePhoto>(find.byType(ScapePhoto).first);
    final cover = groupCardCover(group);
    expect(card.url, cover.url);
    expect(card.asset, cover.asset);

    await tester.pumpWidget(
      _app(
        RoomPhotoPin(
          markerId: group.id,
          roomName: group.roomName,
          coverAsset: group.coverAsset,
          coverUrl: group.coverUrl,
          filled: 1,
          total: 4,
          selected: false,
          onTap: () {},
        ),
      ),
    );
    expect(tester.widget<ScapePhoto>(find.byType(ScapePhoto)).url, _cover);
  });

  testWidgets('the pin sheet shows the house photos, then the theme gallery', (
    tester,
  ) async {
    final database = loadSampleDatabase();
    final base = database.groups.first;
    final house = database.houseById(base.houseId)!;

    Future<List<ScapePhoto>> photosOf(List<String> urls) async {
      final group = base.copyWith(photoUrls: urls);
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
      return tester.widgetList<ScapePhoto>(find.byType(ScapePhoto)).toList();
    }

    final own = await photosOf([_cover, _second, _cover]);
    expect(own.first.url, _cover);
    expect(own.first.asset, base.coverAsset);
    expect(own.skip(1).map((photo) => photo.url), contains(_second));
    expect(own.skip(1).any((photo) => photo.asset == base.coverAsset), isTrue);

    final single = await photosOf([_cover]);
    expect(single.first.url, _cover);
    expect(single.first.asset, base.coverAsset);

    final themed = await photosOf(const []);
    expect(themed.first.url, isEmpty);
    expect(themed.first.asset, base.coverAsset);
  });
}
