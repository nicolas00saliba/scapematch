import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/ui/scape_photo.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/domain/participant.dart';
import 'package:scapematch/features/groups/presentation/group_card.dart';
import 'package:scapematch/features/groups/presentation/group_room_photos.dart';

import 'support/sample_clock.dart';

const _cover = 'assets/demo/parceiros/minos/freak.jpg';
const _vertical =
    'assets/demo/parceiros/verticais/minos-freak-circus-vertical.jpg';
const _signed =
    'https://x.supabase.co/storage/v1/object/sign/room-photos/casa/sala/vertical.jpg?token=t';

void main() {
  test('groupCardCover prefere a arte vertical e cai na foto padrão', () {
    final withAsset = _group(verticalImagePath: _vertical);
    expect(groupCardCover(withAsset), (asset: _vertical, url: ''));

    final withUrl = _group(verticalImageUrl: _signed);
    expect(groupCardCover(withUrl), (asset: '', url: _signed));

    final fallback = _group();
    expect(groupCardCover(fallback), (asset: _cover, url: ''));
  });

  for (final width in [390.0, 1280.0]) {
    final dense = width >= 1280;
    testWidgets(
      'GroupCard usa a arte vertical em ${width.toInt()}px sem overflow',
      (tester) async {
        await _pumpCard(
          tester,
          width: width,
          dense: dense,
          group: _group(verticalImagePath: _vertical),
        );
        final photo = tester.widget<ScapePhoto>(find.byType(ScapePhoto).first);
        expect(photo.asset, _vertical);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'GroupCard cai na foto padrão sem arte vertical em ${width.toInt()}px',
      (tester) async {
        await _pumpCard(
          tester,
          width: width,
          dense: dense,
          group: _group(),
        );
        final photo = tester.widget<ScapePhoto>(find.byType(ScapePhoto).first);
        expect(photo.asset, _cover);
        expect(tester.takeException(), isNull);
      },
    );
  }
}

Future<void> _pumpCard(
  WidgetTester tester, {
  required double width,
  required bool dense,
  required Group group,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(Brightness.light),
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: dense ? 280 : width - 32,
            child: GroupCard(
              group: group,
              now: sampleNow,
              dense: dense,
              onTap: () {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

Group _group({
  String verticalImagePath = '',
  String verticalImageUrl = '',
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
    coverAsset: _cover,
    photoAssets: const [_cover],
    verticalImagePath: verticalImagePath,
    verticalImageUrl: verticalImageUrl,
  );
}
