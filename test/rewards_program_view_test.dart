import 'dart:io';
import 'dart:ui' as ui;

import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/providers/repositories.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/features/catalog/domain/room_category.dart';
import 'package:scapematch/features/reviews/presentation/review_stars.dart';
import 'package:scapematch/features/reviews/presentation/room_reviews_section.dart';
import 'package:scapematch/features/scape_points/domain/scape_wallet.dart';
import 'package:scapematch/features/scape_points/presentation/rewards_program_view.dart';

import 'support/pump_app.dart';
import 'support/sample_clock.dart';

void main() {
  testWidgets('o cartaz mostra as regras e o degrau do jogador', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              RewardsProgramView(
                rules: PublicRewardRules.fallback,
                activeFriendReferrals: 2,
                onIndicateFriends: () {},
                onIndicateHouse: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Programa de Recompensas'), findsOneWidget);
    expect(find.textContaining('sem mínimo e sem limite'), findsWidgets);
    expect(find.textContaining('10% de desconto na primeira reserva'), findsOneWidget);
    expect(find.textContaining('Não soma com os 10%'), findsOneWidget);
    expect(find.textContaining('3x sem juros'), findsOneWidget);
    expect(find.text('Bronze'), findsOneWidget);
    expect(find.text('Prata'), findsOneWidget);
    expect(find.text('Ouro'), findsOneWidget);
    expect(find.textContaining('Faltam 3 indicados ativos para Prata'), findsOneWidget);
    expect(find.textContaining('5% do que ela vender'), findsOneWidget);
    expect(find.textContaining('5% em crédito'), findsWidgets);
    expect(find.textContaining('média de 0,9%'), findsOneWidget);
    expect(find.textContaining('100 pontos'), findsOneWidget);
    expect(find.textContaining('1,00'), findsOneWidget);
  });

  testWidgets('a sala de exemplo mostra estrelas e comentários', (tester) async {
    final room = EscapeRoom(
      id: 'sala-teste',
      houseId: 'casa',
      name: 'O Cofre',
      theme: 'Um cofre',
      category: RoomCategory.mystery,
      capacity: 6,
      durationMinutes: 60,
      difficulty: Difficulty.medium,
      priceCents: 10000,
      rating: const RoomRating(average: 4.5, count: 12),
    );
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                RoomRatingChip(rating: room.rating!),
                RoomReviewsSection(room: room, preview: sampleRoomReviews(room)),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ReviewStars), findsWidgets);
    expect(find.text('4,5 · 12 avaliações'), findsOneWidget);
    expect(find.text('Ana'), findsOneWidget);
    expect(find.text('Caio'), findsOneWidget);
  });

  testWidgets('a conta abre o programa e a sala da home tem estrelas', (
    tester,
  ) async {
    final shots = Platform.environment['SCAPEMATCH_REWARD_SHOTS'] == '1';
    if (shots) await _loadFonts();
    await pumpScapeMatch(
      tester,
      viewport: const Size(390, 844),
      overrides: [clockProvider.overrideWithValue(FixedClock(sampleNow))],
    );
    expect(find.byKey(const Key('rewards-banner')), findsOneWidget);
    if (shots) {
      await _shot(tester, Directory('/opt/cursor/artifacts'), 'jogador-home-390.png');
    }

    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/account/rewards');
    await tester.pumpAndSettle();
    expect(find.text('Programa de recompensas'), findsOneWidget);
    expect(find.byKey(const Key('rewards-program')), findsOneWidget);
    expect(find.textContaining('Não soma com os 10%'), findsOneWidget);
    expect(
      find.text('Bronze. Faltam 3 indicados ativos para Prata.'),
      findsOneWidget,
    );
    expect(ScapeWallet.sample.activeReferrals, 2);
    if (shots) {
      await _shot(
        tester,
        Directory('/opt/cursor/artifacts'),
        'jogador-recompensas-390.png',
      );
    }

    GoRouter.of(tester.element(find.byType(Scaffold).first)).go(
      '/salas/${SampleIds.roomCwbCofre}',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('room-rating-line')), findsOneWidget);
    expect(find.text('Ana'), findsOneWidget);
    if (shots) {
      await _shot(tester, Directory('/opt/cursor/artifacts'), 'jogador-sala-390.png');
    }
  });
}

Future<void> _loadFonts() async {
  const dir = '/home/ubuntu/sdk/flutter/bin/cache/artifacts/material_fonts';
  if (!File('$dir/Roboto-Regular.ttf').existsSync()) return;
  Future<ByteData> bytes(String name) async {
    final data = File('$dir/$name').readAsBytesSync();
    return ByteData.view(Uint8List.fromList(data).buffer);
  }

  final roboto = FontLoader('Roboto')
    ..addFont(bytes('Roboto-Regular.ttf'))
    ..addFont(bytes('Roboto-Medium.ttf'))
    ..addFont(bytes('Roboto-Bold.ttf'));
  final icons = FontLoader('MaterialIcons')
    ..addFont(bytes('MaterialIcons-Regular.otf'));
  await roboto.load();
  await icons.load();
}

Future<void> _shot(WidgetTester tester, Directory dir, String name) async {
  dir.createSync(recursive: true);
  await tester.pump();
  final view = tester.binding.renderViews.first;
  // ignore: invalid_use_of_protected_member
  final layer = view.layer;
  final image = await tester.runAsync(
    () => (layer! as OffsetLayer).toImage(Offset.zero & view.size, pixelRatio: 1),
  );
  final bytes = await tester.runAsync(
    () => image!.toByteData(format: ui.ImageByteFormat.png),
  );
  File('${dir.path}/$name').writeAsBytesSync(bytes!.buffer.asUint8List());
  image!.dispose();
}
