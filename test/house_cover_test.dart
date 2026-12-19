import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/scape_photo.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/catalog/domain/house_listing.dart';
import 'package:scapematch/features/catalog/presentation/house_cover.dart';
import 'package:scapematch/features/catalog/presentation/house_profile_screen.dart';
import 'package:scapematch/features/home/presentation/home_screen.dart';
import 'package:go_router/go_router.dart';

import 'support/pump_app.dart';

const _coverAsset = 'assets/images/venues/minos-cover.jpg';
const _roomAsset = 'assets/demo/parceiros/minos/freak-circus.jpg';
const _signed =
    'https://x.supabase.co/storage/v1/object/sign/venue-covers/casa/cover.jpg?token=t';

EscapeHouse _house({
  String coverImagePath = '',
  String coverUrl = '',
  String logoAsset = 'assets/demo/parceiros/minos/logo.png',
}) {
  return EscapeHouse(
    id: 'casa',
    cityId: 'cwb',
    name: 'Minos Escape Room',
    neighborhood: 'Centro',
    latitude: 0,
    longitude: 0,
    logoAsset: logoAsset,
    coverImagePath: coverImagePath,
    coverUrl: coverUrl,
  );
}

void main() {
  test('a capa da casa usa o asset próprio e ignora foto de sala', () {
    final house = _house(coverImagePath: _coverAsset);
    expect(houseCoverAssetOf(house), _coverAsset);
    expect(houseCoverUrlOf(house), isEmpty);
    expect(houseCoverAssetOf(house), isNot(_roomAsset));
  });

  test('a capa da casa usa a URL assinada do Storage', () {
    final house = _house(coverImagePath: 'casa/cover.jpg', coverUrl: _signed);
    expect(houseCoverAssetOf(house), isEmpty);
    expect(houseCoverUrlOf(house), _signed);
  });

  test('sem cover_image_path a casa fica sem capa de sala', () {
    final house = _house();
    expect(houseCoverAssetOf(house), isEmpty);
    expect(houseCoverUrlOf(house), isEmpty);
  });

  test('o banner no desktop fica perto de 2,2:1 e o celular segue 200', () {
    expect(houseCoverBannerHeight(width: 390, desktop: false), 200);
    expect(
      houseCoverBannerHeight(width: 1120, desktop: true),
      closeTo(1120 / 2.2, 0.01),
    );
    expect(houseCoverBannerHeight(width: 2000, desktop: true), 520);
  });

  testWidgets('perfil da Minos mostra a capa própria, não a sala', (
    tester,
  ) async {
    await pumpScapeMatch(tester);
    final router = GoRouter.of(tester.element(find.byType(HomeScreen)));
    router.go('/casa/cwb-batel');
    await tester.pumpAndSettle();
    expect(find.byType(HouseProfileScreen), findsOneWidget);
    final cover = tester.widget<ScapePhoto>(
      find
          .descendant(
            of: find.byKey(AppKeys.houseCover),
            matching: find.byType(ScapePhoto),
          )
          .first,
    );
    expect(cover.asset, _coverAsset);
    expect(cover.asset, isNot(contains('freak')));
    expect(cover.asset, isNot(contains('demo/parceiros/minos/')));
  });

  testWidgets('sem capa própria o perfil mostra a capa institucional', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Brightness.light),
        home: Scaffold(
          body: SizedBox(
            width: 390,
            height: 200,
            child: HouseCoverBanner(house: _house(logoAsset: '')),
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('house-institutional-cover')), findsOneWidget);
    expect(find.byType(ScapePhoto), findsNothing);
    expect(find.text('ME'), findsOneWidget);
  });

  testWidgets('capa do Storage aparece no banner', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Brightness.light),
        home: Scaffold(
          body: SizedBox(
            width: 390,
            height: 200,
            child: HouseCoverBanner(
              house: _house(coverUrl: _signed),
              url: _signed,
            ),
          ),
        ),
      ),
    );
    final photo = tester.widget<ScapePhoto>(find.byType(ScapePhoto));
    expect(photo.url, _signed);
  });

  testWidgets('banner no desktop respeita a altura proporcional', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await pumpScapeMatch(tester, viewport: const Size(1280, 900));
    final router = GoRouter.of(tester.element(find.byType(HomeScreen)));
    router.go('/casa/${SampleIds.houseCwbRuaXv}');
    await tester.pumpAndSettle();
    final box = tester.getSize(find.byKey(AppKeys.houseCover));
    expect(box.height, closeTo(box.width / 2.2, 1));
    expect(box.height, greaterThan(280));
  });
}
