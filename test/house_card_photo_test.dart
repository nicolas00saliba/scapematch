import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/ui/media_placeholder.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/features/catalog/domain/house_listing.dart';
import 'package:scapematch/features/catalog/domain/room_category.dart';
import 'package:scapematch/features/catalog/presentation/houses_section.dart';
import 'package:scapematch/features/cities/domain/city.dart';

const _signed =
    'https://x.supabase.co/storage/v1/object/sign/room-photos/ninja.jpg?token=t';
const _other =
    'https://x.supabase.co/storage/v1/object/sign/room-photos/outra.jpg?token=t';
const _roomAsset = 'assets/demo/parceiros/ninja/missao-ninja.jpg';
const _logo = 'assets/demo/parceiros/ninja/logo.png';

EscapeHouse _house({String logoAsset = ''}) {
  return EscapeHouse(
    id: 'casa',
    cityId: 'cwb',
    name: 'Ninja Escape Room',
    neighborhood: 'Rebouças',
    latitude: 0,
    longitude: 0,
    logoAsset: logoAsset,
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
  test('a casa sem logo recebe a capa da primeira sala com foto da casa', () {
    final listing = _listings(_house(), [
      _room('sem-foto'),
      _room('missao', photoUrls: [_signed]),
      _room('outra', photoUrls: [_other]),
    ]).single;
    expect(listing.coverUrl, _signed);
  });

  test('a ordem de destaque decide qual sala dá a capa', () {
    final listing = _listings(_house(), [
      _room('a', photoUrls: [_other]),
      _room('b', photoUrls: [_signed], featuredRank: 1),
    ]).single;
    expect(listing.coverUrl, _signed);
  });

  test('casa sem nenhuma foto fica sem capa', () {
    final listing = _listings(_house(), [_room('sem-foto')]).single;
    expect(listing.coverUrl, isEmpty);
    expect(listing.coverAsset, isEmpty);
  });

  testWidgets('cartão da casa mostra a foto que a casa subiu', (tester) async {
    final listing = _listings(_house(), [
      _room('missao', photoUrls: [_signed]),
    ]).single;
    await tester.pumpWidget(_app(listing));
    final images = _images(tester);
    expect(images, hasLength(1));
    expect(images.single, isA<NetworkImage>());
    expect((images.single as NetworkImage).url, _signed);
  });

  testWidgets('sem foto da casa, o cartão usa a foto de sala do app', (
    tester,
  ) async {
    final listing = _listings(_house(), [
      _room('missao', photoAssets: [_roomAsset]),
    ]).single;
    await tester.pumpWidget(_app(listing));
    final images = _images(tester);
    expect(images, hasLength(1));
    expect((images.single as AssetImage).assetName, _roomAsset);
    expect(find.text('NE'), findsNothing);
  });

  testWidgets('a logo da casa vem antes da foto da sala', (tester) async {
    final listing = _listings(_house(logoAsset: _logo), [
      _room('missao', photoUrls: [_signed]),
    ]).single;
    await tester.pumpWidget(_app(listing));
    final images = _images(tester);
    expect(images, hasLength(1));
    expect((images.single as AssetImage).assetName, _logo);
  });

  testWidgets('sem logo e sem foto, o cartão mostra a casa em branco', (
    tester,
  ) async {
    final listing = _listings(_house(), [_room('sem-foto')]).single;
    await tester.pumpWidget(_app(listing));
    expect(find.byType(Image), findsNothing);
    expect(find.text('NE'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is MediaPlaceholder &&
            widget.kind == MediaPlaceholderKind.house,
      ),
      findsOneWidget,
    );
  });

  testWidgets('foto da casa que não carrega cai no ícone da casa', (
    tester,
  ) async {
    // Nos testes, toda imagem de rede falha (HTTP 400).
    final listing = _listings(_house(), [
      _room('missao', photoUrls: [_signed]),
    ]).single;
    await tester.pumpWidget(_app(listing));
    await tester.pumpAndSettle();
    expect(find.text('NE'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is MediaPlaceholder &&
            widget.kind == MediaPlaceholderKind.house,
      ),
      findsOneWidget,
    );
  });
}
