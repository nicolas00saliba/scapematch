import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/core/data/fake_database.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/scape_photo.dart';
import 'package:scapematch/features/catalog/presentation/room_card.dart';
import 'package:scapematch/features/catalog/presentation/room_labels.dart';
import 'package:scapematch/providers/repositories.dart';

import 'support/pump_app.dart';
import 'support/sample_clock.dart';

const _sayonara = 'room-cwb-lab';
const _sayonaraFull =
    'assets/demo/parceiros/verticais/ninja-sayonara-karen-vertical.jpg';
const _sayonaraCard = 'assets/demo/parceiros/ninja/sayonara-karen.jpg';
const _yakuzaFull =
    'assets/demo/parceiros/verticais/ninja-incriminados-pela-yakuza-vertical.jpg';
const _yakuzaCard = 'assets/demo/parceiros/ninja/yakuza-horizontal.jpg';
const _missaoFull =
    'assets/demo/parceiros/verticais/ninja-missao-ninja-vertical.jpg';
const _missaoCard = 'assets/demo/parceiros/ninja/missao-ninja-horizontal.jpg';
const _storageUrl =
    'https://x.supabase.co/storage/v1/object/sign/room-photos/ninja-antiga.jpg?token=t';

void main() {
  test(
    'o corte horizontal sai da foto inteira, sem trocar as outras salas',
    () {
      expect(roomLandscapeAsset(_sayonaraFull), _sayonaraCard);
      expect(roomLandscapeAsset(_yakuzaFull), _yakuzaCard);
      expect(roomLandscapeAsset(_missaoFull), _missaoCard);
      expect(roomFramedAsset(_missaoFull, wide: false), _missaoCard);
      expect(
        roomFramedAsset('assets/demo/parceiros/minos/billy.jpg', wide: false),
        'assets/demo/parceiros/minos/billy.jpg',
      );
      expect(
        roomPhotoIsFullPortrait(
          'assets/demo/parceiros/synapse/experimento.jpg',
        ),
        isFalse,
      );
    },
  );

  for (final room in [
    (_sayonara, 'Sayonara, Karen...', _sayonaraFull, _sayonaraCard),
    (
      SampleIds.roomCwbCaldeira,
      'Incriminados pela Yakuza',
      _yakuzaFull,
      _yakuzaCard,
    ),
    (SampleIds.roomCwbCofre, 'Missão Ninja', _missaoFull, _missaoCard),
  ]) {
    testWidgets('${room.$2} mostra a foto inteira em 390 px', (tester) async {
      await _openRoom(tester, room.$1, const Size(390, 844));
      _expectPortraitProfile(tester, room.$3);
      expect(find.byKey(AppKeys.scapeBack), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Fotos'),
        240,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Fotos'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('${room.$2} mostra a foto inteira em tela larga', (
      tester,
    ) async {
      await _openRoom(tester, room.$1, const Size(1280, 800));
      _expectPortraitProfile(tester, room.$3);
      final hero = tester.getSize(find.byKey(AppKeys.roomHero));
      expect(hero.height, lessThanOrEqualTo(560));
      expect(hero.width / hero.height, closeTo(9 / 16, 0.02));
      expect(tester.takeException(), isNull);
    });

    testWidgets('${room.$2} no cartão usa o corte horizontal', (tester) async {
      await pumpScapeMatch(tester, viewport: const Size(390, 844));
      final card = await _revealRoomCard(tester, room.$1);
      final photo = tester.widget<ScapePhoto>(card);
      expect(photo.asset, room.$4);
      expect(photo.fit, BoxFit.cover);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('no celular, a foto da faixa abre inteira e o voltar fecha', (
    tester,
  ) async {
    await _openRoom(tester, SampleIds.roomCwbCofre, const Size(390, 844));
    await tester.ensureVisible(find.byKey(AppKeys.roomGalleryPhoto(0)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(AppKeys.roomGalleryPhoto(0)));
    await tester.pumpAndSettle();

    expect(find.byKey(AppKeys.roomPhotoViewer), findsOneWidget);
    final close = tester.getSize(find.byKey(AppKeys.roomPhotoClose));
    expect(close.width, greaterThanOrEqualTo(48));
    expect(close.height, greaterThanOrEqualTo(48));
    expect(find.bySemanticsLabel('Fechar foto'), findsWidgets);
    final photo = tester.widget<ScapePhoto>(
      find.descendant(
        of: find.byKey(AppKeys.roomPhotoViewer),
        matching: find.byType(ScapePhoto),
      ),
    );
    expect(photo.asset, _missaoFull);
    expect(photo.fit, BoxFit.contain);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.roomPhotoViewer), findsNothing);
    expect(
      find.byKey(AppKeys.roomDetail(SampleIds.roomCwbCofre)),
      findsOneWidget,
    );

    await tester.tap(find.byKey(AppKeys.roomGalleryPhoto(0)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(AppKeys.roomPhotoClose));
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.roomPhotoViewer), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no site, a miniatura continua trocando a capa', (tester) async {
    final database = loadSampleDatabase();
    final room = database.roomById(SampleIds.roomCwbCofre)!;
    database.replaceRoom(
      room.copyWith(
        photoPaths: [_missaoFull, _storageUrl],
        photoUrls: [_storageUrl],
      ),
    );
    await _openRoom(
      tester,
      SampleIds.roomCwbCofre,
      const Size(1280, 800),
      database: database,
    );
    expect(_hero(tester).asset, _missaoFull);
    await tester.ensureVisible(find.byKey(AppKeys.roomGalleryPhoto(1)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(AppKeys.roomGalleryPhoto(1)));
    await tester.pumpAndSettle();
    expect(_hero(tester).url, _storageUrl);
    expect(find.byKey(AppKeys.roomPhotoViewer), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('asset e URL misturados mantêm a foto do André na frente', (
    tester,
  ) async {
    final database = loadSampleDatabase();
    final room = database.roomById(SampleIds.roomCwbCofre)!;
    database.replaceRoom(
      room.copyWith(
        photoPaths: [_missaoFull, _storageUrl],
        photoUrls: [_storageUrl],
      ),
    );
    await pumpScapeMatch(
      tester,
      viewport: const Size(390, 844),
      overrides: [fakeDatabaseProvider.overrideWithValue(database)],
    );
    final card = await _revealRoomCard(tester, SampleIds.roomCwbCofre);
    final cardPhoto = tester.widget<ScapePhoto>(card);
    expect(cardPhoto.asset, _missaoCard);
    expect(cardPhoto.url, isEmpty);

    GoRouter.of(tester.element(find.byType(Scaffold).first))
        .go('/sala/${SampleIds.roomCwbCofre}');
    await tester.pumpAndSettle();
    expect(_hero(tester).asset, _missaoFull);
    expect(_hero(tester).url, isEmpty);
    final strip = tester
        .widgetList<ScapePhoto>(
          find.descendant(
            of: find.byKey(AppKeys.roomGallery),
            matching: find.byType(ScapePhoto),
          ),
        )
        .toList();
    expect(strip.first.asset, _missaoFull);
    expect(strip.last.url, _storageUrl);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sala só com URL continua na foto da casa', (tester) async {
    final database = loadSampleDatabase();
    final room = database.roomById(SampleIds.roomCwbCofre)!;
    database.replaceRoom(room.copyWith(photoUrls: [_storageUrl]));
    await _openRoom(
      tester,
      SampleIds.roomCwbCofre,
      const Size(390, 844),
      database: database,
    );
    expect(_hero(tester).url, _storageUrl);
    expect(tester.takeException(), isNull);
  });

  testWidgets('o Hero do cartão para a capa em pé não quebra', (tester) async {
    await pumpScapeMatch(tester, viewport: const Size(390, 844));
    final card = await _revealRoomCard(tester, SampleIds.roomCwbCofre);
    await tester.tap(card);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(_hero(tester).asset, _missaoFull);
    expect(find.byType(RoomCard), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _openRoom(
  WidgetTester tester,
  String roomId,
  Size size, {
  FakeDatabase? database,
}) async {
  await pumpScapeMatch(
    tester,
    viewport: size,
    overrides: [
      if (database != null) fakeDatabaseProvider.overrideWithValue(database),
    ],
  );
  GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/sala/$roomId');
  await tester.pumpAndSettle();
}

void _expectPortraitProfile(WidgetTester tester, String asset) {
  final hero = _hero(tester);
  expect(hero.asset, asset);
  expect(hero.fit, BoxFit.contain);
  final size = tester.getSize(find.byKey(AppKeys.roomHero));
  expect(size.width / size.height, closeTo(9 / 16, 0.02));
  final strip = tester.widget<ScapePhoto>(
    find.descendant(
      of: find.byKey(AppKeys.roomGallery),
      matching: find.byType(ScapePhoto),
    ),
  );
  expect(strip.asset, asset);
  expect(strip.fit, BoxFit.contain);
  final thumb = tester.getSize(
    find.descendant(
      of: find.byKey(AppKeys.roomGallery),
      matching: find.byType(ScapePhoto),
    ),
  );
  expect(thumb.width / thumb.height, closeTo(9 / 16, 0.05));
}

Future<Finder> _revealRoomCard(WidgetTester tester, String roomId) async {
  final target = find.byKey(AppKeys.roomCard(roomId));
  await tester.scrollUntilVisible(
    find.byKey(AppKeys.roomsCarousel),
    400,
    scrollable: verticalScrollable,
  );
  final scrollable = find.descendant(
    of: find.byKey(AppKeys.roomsCarousel),
    matching: find.byWidgetPredicate(
      (widget) => widget is Scrollable && widget.axis == Axis.horizontal,
    ),
  );
  for (var step = 0; step < 30; step++) {
    if (target.evaluate().isNotEmpty) {
      final rect = tester.getRect(target.first);
      final view = tester.getRect(scrollable);
      if (rect.left >= view.left - 1 && rect.right <= view.right + 1) {
        await tester.ensureVisible(target.first);
        await tester.pumpAndSettle();
        return target.first;
      }
    }
    final next = find.byKey(AppKeys.carouselNext('rooms'));
    expect(next, findsOneWidget);
    await tester.ensureVisible(next);
    await tester.tap(next);
    await tester.pumpAndSettle();
  }
  fail('não achei o cartão $roomId');
}

ScapePhoto _hero(WidgetTester tester) {
  return tester.widget<ScapePhoto>(
    find.descendant(
      of: find.byKey(AppKeys.roomHero, skipOffstage: false),
      matching: find.byType(ScapePhoto, skipOffstage: false),
      skipOffstage: false,
    ),
  );
}
