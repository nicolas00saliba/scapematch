import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/media_placeholder.dart';
import 'package:scapematch/core/ui/scape_photo.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/groups/data/fake_group_repository.dart';
import 'package:scapematch/features/groups/data/supabase_group_repository.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/domain/participant.dart';
import 'package:scapematch/features/groups/presentation/group_card.dart';
import 'package:scapematch/features/groups/presentation/group_detail_screen.dart';
import 'package:scapematch/features/groups/presentation/group_room_photos.dart';
import 'package:scapematch/features/groups/presentation/invite_card.dart';
import 'package:scapematch/features/groups/presentation/my_group_card.dart';
import 'package:scapematch/features/groups/presentation/payment_confirmed_view.dart';
import 'package:scapematch/features/growth/domain/next_escape.dart';
import 'package:scapematch/features/map/domain/nearby_group.dart';
import 'package:scapematch/features/map/presentation/group_pin_sheet.dart';
import 'package:scapematch/features/map/presentation/map_pin.dart';
import 'package:scapematch/providers/repositories.dart';

import 'support/pump_app.dart';
import 'support/sample_clock.dart';

const _asset = 'assets/demo/parceiros/minos/freak.jpg';
const _assetSecond = 'assets/demo/parceiros/minos/billy.jpg';
const _signed =
    'https://x.supabase.co/storage/v1/object/sign/room-photos/ninja.jpg?token=t';
const _theme = 'assets/images/news/terror.jpg';

void main() {
  test('SupabaseGroupRepository separa asset oficial e URL assinada', () {
    final local = groupRoomPhotoFields(const [_asset, _assetSecond]);
    expect(local.photoAssets, [_asset, _assetSecond]);
    expect(local.photoUrls, isEmpty);
    expect(local.coverAsset, _asset);

    final uploaded = groupRoomPhotoFields(const [_signed]);
    expect(uploaded.photoAssets, isEmpty);
    expect(uploaded.photoUrls, [_signed]);
    expect(uploaded.coverAsset, isEmpty);

    final mixed = groupRoomPhotoFields(const [_asset, _signed]);
    expect(mixed.photoAssets, [_asset]);
    expect(mixed.photoUrls, [_signed]);
    expect(mixed.coverAsset, _asset);
  });

  test('capa https ignora caminho assets que tenha caído em photoUrls', () {
    final group = _group(photoUrls: const [_asset, _signed]);
    expect(group.coverUrl, _signed);
    expect(groupCoverAsset(group), _asset);
  });

  test('a faixa do grupo mostra asset e https juntos', () {
    final group = _group(
      photoAssets: const [_asset],
      photoUrls: const [_signed],
      coverAsset: _asset,
    );
    expect(groupRoomPhotos(group), [
      (asset: '', url: _signed),
      (asset: _asset, url: ''),
    ]);
  });

  testWidgets('ScapePhoto trata URL assets como arquivo local', (tester) async {
    await tester.pumpWidget(
      _app(const SizedBox(height: 120, child: ScapePhoto(url: _asset))),
    );
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.image, isA<AssetImage>());
    expect((image.image as AssetImage).assetName, _asset);
    expect(find.byType(MediaPlaceholder), findsWidgets);
  });

  testWidgets('ScapePhoto ainda recusa URL que não é https nem asset', (
    tester,
  ) async {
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

  testWidgets('GroupCard mostra a foto assets da sala parceira', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        GroupCard(
          group: _group(photoUrls: const [_asset], coverAsset: ''),
          onTap: () {},
          now: sampleNow,
        ),
      ),
    );
    final photo = tester.widget<ScapePhoto>(find.byType(ScapePhoto).first);
    expect(photo.asset, _asset);
    final image = tester.widget<Image>(find.byType(Image).first);
    expect(image.image, isA<AssetImage>());
    expect((image.image as AssetImage).assetName, _asset);
  });

  testWidgets('GroupCard mostra a URL assinada da casa', (tester) async {
    await tester.pumpWidget(
      _app(
        GroupCard(
          group: _group(photoUrls: const [_signed]),
          onTap: () {},
          now: sampleNow,
        ),
      ),
    );
    final photo = tester.widget<ScapePhoto>(find.byType(ScapePhoto).first);
    expect(photo.url, _signed);
    expect(
      tester.widget<Image>(find.byType(Image).first).image,
      isA<NetworkImage>(),
    );
  });

  testWidgets('MyGroupCard mostra o asset oficial, não o placeholder', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        SizedBox(
          width: 360,
          child: MyGroupCard(
            group: _group(photoUrls: const [_asset]),
            member: _group().participants.first,
            onTap: () {},
            onInvite: () {},
            onHouse: () {},
          ),
        ),
      ),
    );
    expect(
      find.byKey(const Key('my-group-cover-fallback-freak')),
      findsNothing,
    );
    final image = tester.widget<Image>(find.byType(Image));
    expect((image.image as AssetImage).assetName, _asset);
  });

  testWidgets('convite, pino e folha do mapa mostram o asset da sala', (
    tester,
  ) async {
    final group = _group(photoAssets: const [_asset], coverAsset: _asset);
    final house = loadSampleDatabase().houseById(group.houseId)!;

    await tester.pumpWidget(_app(InviteCard(group: group, withPhoto: true)));
    expect(
      (tester.widget<Image>(find.byType(Image).first).image as AssetImage)
          .assetName,
      _asset,
    );

    await tester.pumpWidget(
      _app(
        RoomPhotoPin(
          markerId: group.id,
          roomName: group.roomName,
          coverAsset: groupCoverAsset(group),
          coverUrl: group.coverUrl,
          filled: 1,
          total: 4,
          selected: false,
          onTap: () {},
        ),
      ),
    );
    expect(
      (tester.widget<Image>(find.byType(Image).first).image as AssetImage)
          .assetName,
      _asset,
    );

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
      tester.widgetList<ScapePhoto>(find.byType(ScapePhoto)).first.asset,
      _asset,
    );
  });

  testWidgets('pagamento confirmado mostra próxima sala com URL assinada', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        PaymentConfirmedView(
          paid: true,
          amountLabel: 'R\$ 90,00',
          onClose: () {},
          nextRooms: const [
            NextEscapeRoom(
              roomId: 'ninja',
              name: 'Missão Ninja',
              houseName: 'Ninja Escape Room',
              priceCents: 9000,
              coverAsset: '',
              coverUrl: _signed,
            ),
          ],
        ),
      ),
    );
    final photo = tester.widget<ScapePhoto>(find.byType(ScapePhoto));
    expect(photo.url, _signed);
    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('pagamento confirmado mostra próxima sala com asset oficial', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        PaymentConfirmedView(
          paid: true,
          amountLabel: 'R\$ 90,00',
          onClose: () {},
          nextRooms: const [
            NextEscapeRoom(
              roomId: 'freak',
              name: 'Freak Circus',
              houseName: 'Minos Escape Room',
              priceCents: 9000,
              coverAsset: _asset,
            ),
          ],
        ),
      ),
    );
    final photo = tester.widget<ScapePhoto>(find.byType(ScapePhoto));
    expect(photo.asset, _asset);
    expect(
      (tester.widget<Image>(find.byType(Image)).image as AssetImage).assetName,
      _asset,
    );
  });

  testWidgets(
    'GroupDetailScreen mostra asset oficial mesmo no formato cru de produção',
    (tester) async {
      final clock = FixedClock(sampleNow);
      final database = loadSampleDatabase();
      final index = database.groups.indexWhere(
        (group) => group.id == 'grp-cwb-tumba-quase',
      );
      database.groups[index] = database.groups[index].copyWith(
        coverAsset: '',
        photoAssets: const [],
        photoUrls: const [_asset, _assetSecond],
      );
      final groups = FakeGroupRepository(
        database,
        clock: clock,
        latency: Duration.zero,
      );

      await pumpScapeMatch(
        tester,
        overrides: [
          clockProvider.overrideWithValue(clock),
          fakeDatabaseProvider.overrideWithValue(database),
          groupRepositoryProvider.overrideWithValue(groups),
        ],
      );
      await tester.enterText(find.byKey(AppKeys.groupSearch), 'Freak');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(AppKeys.groupCard('grp-cwb-tumba-quase')));
      await tester.pumpAndSettle();

      expect(find.byType(GroupDetailScreen), findsOneWidget);
      final cover = tester.widget<ScapePhoto>(
        find.descendant(
          of: find.byKey(AppKeys.groupCover),
          matching: find.byType(ScapePhoto),
        ),
      );
      expect(cover.asset, _asset);
      final gallery = tester.widgetList<ScapePhoto>(
        find.descendant(
          of: find.byKey(AppKeys.groupRoomGallery),
          matching: find.byType(ScapePhoto),
        ),
      );
      expect(gallery.map((photo) => photo.asset), [_asset, _assetSecond]);
      expect(
        find.descendant(
          of: find.byKey(AppKeys.groupCover),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Image &&
                widget.image is AssetImage &&
                (widget.image as AssetImage).assetName == _asset,
          ),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('GroupDetailScreen mostra URL assinada da casa', (tester) async {
    final clock = FixedClock(sampleNow);
    final database = loadSampleDatabase();
    final index = database.groups.indexWhere(
      (group) => group.id == SampleIds.groupCwbCofreAlmost,
    );
    database.groups[index] = database.groups[index].copyWith(
      photoUrls: const [_signed],
    );
    final groups = FakeGroupRepository(
      database,
      clock: clock,
      latency: Duration.zero,
    );

    await pumpScapeMatch(
      tester,
      overrides: [
        clockProvider.overrideWithValue(clock),
        fakeDatabaseProvider.overrideWithValue(database),
        groupRepositoryProvider.overrideWithValue(groups),
      ],
    );
    await tester.enterText(find.byKey(AppKeys.groupSearch), 'Missão');
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(AppKeys.groupCard(SampleIds.groupCwbCofreAlmost)),
    );
    await tester.pumpAndSettle();

    final cover = tester.widget<ScapePhoto>(
      find.descendant(
        of: find.byKey(AppKeys.groupCover),
        matching: find.byType(ScapePhoto),
      ),
    );
    expect(cover.url, _signed);
    final gallery = tester.widgetList<ScapePhoto>(
      find.descendant(
        of: find.byKey(AppKeys.groupRoomGallery),
        matching: find.byType(ScapePhoto),
      ),
    );
    expect(gallery.first.url, _signed);
    expect(gallery.any((photo) => photo.asset.isNotEmpty), isTrue);
  });

  test('imagem de tema continua fora da capa do grupo', () {
    expect(groupCoverAsset(_group(coverAsset: _theme)), isEmpty);
    expect(myGroupRoomPhoto(_group(coverAsset: _theme)), isEmpty);
  });
}

Group _group({
  List<String> photoUrls = const [],
  List<String> photoAssets = const [],
  String coverAsset = '',
}) {
  return Group(
    id: 'freak',
    cityId: 'curitiba',
    cityName: 'Curitiba',
    houseId: 'cwb-batel',
    houseName: 'Minos Escape Room',
    neighborhood: 'Centro',
    roomId: 'room-cwb-tumba',
    roomName: 'Freak Circus',
    roomTheme: 'Terror',
    roomCapacity: 6,
    durationMinutes: 60,
    difficulty: Difficulty.medium,
    slotId: 'slot',
    startsAt: sampleNow.add(const Duration(hours: 3)),
    filledSpots: 2,
    totalSpots: 6,
    participants: const [
      Participant(
        id: 'm1',
        userId: 'eu',
        displayName: 'Eu',
        isCreator: true,
        isLocalUser: true,
      ),
    ],
    priceCents: 12000,
    coverAsset: coverAsset,
    photoAssets: photoAssets,
    photoUrls: photoUrls,
  );
}

Widget _app(Widget child) {
  return MaterialApp(
    theme: buildAppTheme(Brightness.light),
    home: Scaffold(body: Center(child: child)),
  );
}
