import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/scape_photo.dart';
import 'package:scapematch/features/catalog/presentation/room_detail_screen.dart';

import 'support/pump_app.dart';

const _photo = 'assets/demo/parceiros/ninja/missao-ninja.jpg';

void main() {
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
