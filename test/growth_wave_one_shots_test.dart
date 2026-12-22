import 'dart:io';
import 'dart:ui' as ui;

import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/domain/participant.dart';
import 'package:scapematch/features/groups/presentation/group_card.dart';
import 'package:scapematch/features/groups/presentation/invite_card.dart';
import 'package:scapematch/features/groups/presentation/payment_confirmed_view.dart';
import 'package:scapematch/features/growth/domain/next_escape.dart';
import 'package:scapematch/features/payments/presentation/seat_price_view.dart';
import 'package:scapematch/features/scape_points/domain/free_session_progress.dart';
import 'package:scapematch/features/scape_points/domain/passport_book.dart';
import 'package:scapematch/features/scape_points/domain/scape_wallet.dart';
import 'package:scapematch/features/scape_points/presentation/free_session_progress_bar.dart';
import 'package:scapematch/features/scape_points/presentation/passport_callout_view.dart';

/// Prints da Onda 1. `SCAPEMATCH_GROWTH_SHOTS=<pasta>` liga. Sem isso, não faz nada.
void main() {
  testWidgets('prints da onda 1', (tester) async {
    final out = Platform.environment['SCAPEMATCH_GROWTH_SHOTS'];
    if (out == null || out.isEmpty) return;
    final dir = Directory(out)..createSync(recursive: true);
    await tester.runAsync(_loadFonts);
    tester.view.physicalSize = const Size(390, 1100);
    tester.view.devicePixelRatio = 1;
    final now = DateTime(2026, 12, 17, 12);
    final group = _group(now);

    await _frame(
      tester,
      dir,
      '1-1-parcela.png',
      const Scaffold(
        body: Padding(
          padding: EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'O Cofre',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
              SizedBox(height: 12),
              SeatPriceView(priceCents: 9000),
              SizedBox(height: 24),
              Text(
                'Abaixo de R\$ 15',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              SizedBox(height: 8),
              SeatPriceView(priceCents: 1400),
            ],
          ),
        ),
      ),
    );

    await _frame(
      tester,
      dir,
      '1-2-falta-1.png',
      Scaffold(body: GroupCard(group: group, now: now, onTap: () {})),
    );

    await _frame(
      tester,
      dir,
      '1-3-checkout-pontos.png',
      Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Pagar minha parte',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            const SeatPriceView(priceCents: 9000, perPerson: false),
            const SizedBox(height: 12),
            const FreeSessionGoalView(
              points: 1800,
              quote: FreeSessionQuote.ready(9000),
            ),
            const SizedBox(height: 8),
            Text(checkoutCashbackLine(PublicRewardRules.fallback)),
            const SizedBox(height: 16),
            const Text('Escolha Pix ou cartão. Nada fica marcado antes.'),
          ],
        ),
      ),
    );

    await _frame(
      tester,
      dir,
      '1-4-pos-pagamento.png',
      Scaffold(
        body: PaymentConfirmedView(
          paid: true,
          amountLabel: 'R\$ 90,00',
          roomName: 'O Cofre',
          houseName: 'Ninja',
          startsAt: group.startsAt,
          onClose: () {},
          onInvite: () {},
          availablePoints: 1800,
          freeSessionQuote: const FreeSessionQuote.ready(9000),
          cashbackLine: checkoutCashbackLine(PublicRewardRules.fallback),
          nextRooms: const [
            NextEscapeRoom(
              roomId: 'templo',
              name: 'Templo',
              houseName: 'Ninja Escape',
              priceCents: 8000,
              coverAsset: '',
            ),
            NextEscapeRoom(
              roomId: 'boate',
              name: 'Boate 319',
              houseName: 'Escape Master',
              priceCents: 7800,
              coverAsset: '',
            ),
          ],
          onOpenRoom: (_) {},
        ),
      ),
    );

    await _frame(
      tester,
      dir,
      '1-5-cartao-convite.png',
      Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: InviteCard(group: group, withPhoto: true),
        ),
      ),
    );

    await _frame(
      tester,
      dir,
      '1-6-passaporte.png',
      Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            PassportCalloutView(
              book: PassportBook(
                enabled: true,
                distinctRooms: 2,
                nextRooms: 5,
                nextPoints: 500,
                stamps: const [],
                milestones: const [],
                gifts: const [],
              ),
            ),
          ],
        ),
      ),
    );
  });
}

Future<void> _loadFonts() async {
  const dir = '/home/ubuntu/flutter/bin/cache/artifacts/material_fonts';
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

Future<void> _frame(
  WidgetTester tester,
  Directory dir,
  String name,
  Widget home,
) async {
  await tester.pumpWidget(const SizedBox.shrink());
  final theme = buildAppTheme(Brightness.light);
  await tester.pumpWidget(
    MaterialApp(
      theme: theme.copyWith(
        textTheme: theme.textTheme.apply(fontFamily: 'Roboto'),
        primaryTextTheme: theme.primaryTextTheme.apply(fontFamily: 'Roboto'),
      ),
      home: home,
    ),
  );
  await tester.pumpAndSettle();
  final view = tester.binding.renderViews.first;
  // ignore: invalid_use_of_protected_member
  final layer = view.layer! as OffsetLayer;
  final image = await tester.runAsync(
    () => layer.toImage(Offset.zero & view.size, pixelRatio: 2),
  );
  final bytes = await tester.runAsync(
    () => image!.toByteData(format: ui.ImageByteFormat.png),
  );
  File('${dir.path}/$name').writeAsBytesSync(bytes!.buffer.asUint8List());
  image!.dispose();
}

Group _group(DateTime now) {
  return Group(
    id: 'g-shot',
    cityId: 'c',
    cityName: 'Curitiba',
    houseId: 'h',
    houseName: 'Ninja',
    neighborhood: 'Centro',
    roomId: 'r',
    roomName: 'O Cofre',
    roomTheme: 'Mistério',
    roomCapacity: 8,
    durationMinutes: 60,
    difficulty: Difficulty.medium,
    slotId: 's',
    startsAt: DateTime(2026, 12, 20, 19),
    filledSpots: 3,
    totalSpots: 6,
    participants: const [
      Participant(
        id: 'p0',
        displayName: 'Marina',
        isCreator: true,
        isLocalUser: false,
      ),
      Participant(
        id: 'p1',
        displayName: 'Caio',
        isCreator: false,
        isLocalUser: false,
      ),
      Participant(
        id: 'p2',
        displayName: 'Helena',
        isCreator: false,
        isLocalUser: false,
      ),
    ],
    priceCents: 9000,
    minimumSpots: 4,
    closesAt: now.add(const Duration(days: 2)),
    coverAsset: 'assets/images/rooms/aventura.jpg',
  );
}
