import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/features/catalog/domain/house_listing.dart';
import 'package:scapematch/features/catalog/domain/room_category.dart';
import 'package:scapematch/features/catalog/presentation/houses_section.dart';
import 'package:scapematch/features/cities/domain/city.dart';

const _signed =
    'https://x.supabase.co/storage/v1/object/sign/room-photos/ninja.jpg?token=t';
const _roomAsset = 'assets/demo/parceiros/ninja/missao-ninja.jpg';
const _logo = 'assets/demo/parceiros/ninja/logo.png';

EscapeHouse _house({String logoAsset = '', String coverImagePath = ''}) {
  return EscapeHouse(
    id: 'casa',
    cityId: 'cwb',
    name: 'Ninja Escape Room',
    neighborhood: 'Rebouças',
    latitude: 0,
    longitude: 0,
    logoAsset: logoAsset,
    coverImagePath: coverImagePath,
  );
}

EscapeRoom _room(
  String id, {
  List<String> photoUrls = const [],
  List<String> photoAssets = const [],
  int? featuredRank,
  String name = 'Sala',
}) {
  return EscapeRoom(
    id: id,
    houseId: 'casa',
    name: name,
    theme: '',
    category: RoomCategory.adventure,
    capacity: 6,
    durationMinutes: 60,
    difficulty: Difficulty.medium,
    priceCents: 9000,
    photoUrls: photoUrls,
    photoAssets: photoAssets,
    featuredRank: featuredRank,
  );
}

List<HouseListing> _listings(EscapeHouse house, List<EscapeRoom> rooms) {
  return assembleHouseListings(
    cityId: 'cwb',
    cities: const {
      'cwb': City(id: 'cwb', name: 'Curitiba', stateCode: 'PR', stateName: ''),
    },
    houses: [house],
    rooms: rooms,
  );
}

Widget _app(HouseListing listing) {
  return MaterialApp(
    theme: buildAppTheme(Brightness.light),
    home: Scaffold(
      body: Center(
        child: SizedBox(width: 260, child: HouseCard(listing: listing)),
      ),
    ),
  );
}

List<ImageProvider> _images(WidgetTester tester) {
  return [
    for (final image in tester.widgetList<Image>(find.byType(Image)))
      image.image,
  ];
}

void main() {
  test('foto de sala nunca vira capa da casa', () {
    final listing = _listings(_house(), [
      _room('sem-foto'),
      _room('missao', photoUrls: [_signed]),
      _room('outra', photoAssets: [_roomAsset]),
    ]).single;
    expect(listing.coverUrl, isEmpty);
    expect(listing.coverAsset, isEmpty);
  });

  test('a capa própria da casa entra no listing', () {
    final listing = _listings(
      _house(coverImagePath: 'assets/images/venues/ninja-cover.jpg'),
      [
        _room('missao', photoAssets: [_roomAsset]),
      ],
    ).single;
    expect(listing.coverAsset, 'assets/images/venues/ninja-cover.jpg');
    expect(listing.coverUrl, isEmpty);
  });

  testWidgets('sem logo, o cartão usa a capa própria da casa', (tester) async {
    final listing = _listings(
      _house(coverImagePath: 'assets/images/venues/ninja-cover.jpg'),
      [
        _room('missao', photoAssets: [_roomAsset]),
      ],
    ).single;
    await tester.pumpWidget(_app(listing));
    final images = _images(tester);
    expect(images, hasLength(1));
    expect(
      (images.single as AssetImage).assetName,
      'assets/images/venues/ninja-cover.jpg',
    );
  });

  testWidgets('sem logo e sem capa, o cartão usa a capa institucional', (
    tester,
  ) async {
    final listing = _listings(_house(), [
      _room('missao', photoAssets: [_roomAsset], photoUrls: [_signed]),
    ]).single;
    await tester.pumpWidget(_app(listing));
    expect(find.byKey(const Key('house-institutional-cover')), findsOneWidget);
    expect(find.text('NE'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName == _roomAsset,
      ),
      findsNothing,
    );
  });

  testWidgets('a logo da casa continua na faixa do cartão', (tester) async {
    final listing = _listings(_house(logoAsset: _logo), [
      _room('missao', photoUrls: [_signed]),
    ]).single;
    await tester.pumpWidget(_app(listing));
    final images = _images(tester);
    expect(images, hasLength(1));
    expect((images.single as AssetImage).assetName, _logo);
  });
}
