import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/retry.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/formatting/money_format.dart';
import 'package:scapematch/core/mode/app_mode.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/features/catalog/domain/room_category.dart';
import 'package:scapematch/features/catalog/domain/room_listing.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/domain/one_seat_call.dart';
import 'package:scapematch/features/groups/domain/participant.dart';
import 'package:scapematch/features/groups/presentation/group_card.dart';
import 'package:scapematch/features/groups/presentation/group_seat_facts.dart';
import 'package:scapematch/features/groups/presentation/invite_card.dart';
import 'package:scapematch/features/groups/presentation/invite_card_png.dart';
import 'package:scapematch/features/groups/presentation/invite_sheet.dart';
import 'package:scapematch/features/groups/presentation/pay_share_sheet.dart';
import 'package:scapematch/features/growth/domain/next_escape.dart';
import 'package:scapematch/features/payments/domain/card_installments.dart';
import 'package:scapematch/features/payments/presentation/seat_price_view.dart';
import 'package:scapematch/features/scape_points/domain/free_session_progress.dart';
import 'package:scapematch/features/scape_points/domain/passport_book.dart';
import 'package:scapematch/features/scape_points/domain/passport_callout.dart';
import 'package:scapematch/features/scape_points/domain/scape_wallet.dart';
import 'package:scapematch/features/scape_points/presentation/passport_callout_view.dart';
import 'package:scapematch/providers/repositories.dart';

void main() {
  final now = DateTime(2026, 12, 17, 12);

  test('3x só aparece quando a parcela chega a R\$ 5', () {
    expect(showsThreeInterestFreeInstallments(1499), isFalse);
    expect(threeInterestFreeInstallmentCents(1499), isNull);
    expect(showsThreeInterestFreeInstallments(1500), isTrue);
    expect(threeInterestFreeInstallmentCents(1500), 500);
    expect(threeInterestFreeInstallmentCents(9000), 3000);
  });

  testWidgets('abaixo de R\$ 15 fica só o preço cheio', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SeatPriceView(priceCents: 1400))),
    );
    expect(find.byKey(const Key('seat-price-installments')), findsNothing);
    expect(find.text('${formatPrice(1400)} por pessoa'), findsOneWidget);
  });

  testWidgets('R\$ 15 ou mais destaca 3x e deixa o cheio menor', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SeatPriceView(priceCents: 1500))),
    );
    expect(find.text('3x de ${formatPrice(500)} sem juros'), findsOneWidget);
    expect(find.text('${formatPrice(1500)} por pessoa'), findsOneWidget);
  });

  test('selo de falta 1 só com o prazo real e uma vaga de verdade', () {
    final open = oneSeatCallFor(_group(filled: 3, minimum: 4), now);
    expect(open, isNotNull);
    expect(open!.confirmBy, now.add(const Duration(days: 2)));
    expect(open.deadline, contains('confirma até'));
    expect(oneSeatCallFor(_group(filled: 2, minimum: 4), now), isNull);
    expect(
      oneSeatCallFor(_group(filled: 3, minimum: 4, confirmed: true), now),
      isNull,
    );
    expect(
      oneSeatCallFor(
        _group(
          filled: 3,
          minimum: 4,
          closesAt: now.subtract(const Duration(hours: 1)),
        ),
        now,
      ),
      isNull,
    );
    expect(
      oneSeatCallFor(_group(filled: 3, minimum: 4, total: 3), now),
      isNull,
    );
  });

  testWidgets('o cartão mostra o selo uma vez, dentro do box', (tester) async {
    final group = _group(filled: 3, minimum: 4);
    await _pumpCard(tester, group, now);
    expect(find.text(OneSeatCall.badge), findsOneWidget);
    expect(find.byKey(Key('one-seat-badge-${group.id}')), findsOneWidget);
    expect(find.textContaining('confirma até'), findsOneWidget);
    expect(find.text(OneSeatCall.button), findsOneWidget);
  });

  testWidgets('a grade densa também não duplica o selo', (tester) async {
    final group = _group(filled: 3, minimum: 4);
    await _pumpCard(tester, group, now, dense: true);
    expect(find.text(OneSeatCall.badge), findsOneWidget);
    expect(find.byKey(Key('one-seat-${group.id}')), findsOneWidget);
    expect(find.text(OneSeatCall.button), findsNothing);
    expect(find.textContaining('confirma até'), findsNothing);
  });

  testWidgets('o selo denso passa de 4,5:1', (tester) async {
    final group = _group(filled: 3, minimum: 4);
    await _pumpCard(tester, group, now, dense: true);
    final box = tester.widget<DecoratedBox>(
      find.byKey(Key('one-seat-${group.id}')),
    );
    final text = tester.widget<Text>(
      find.byKey(Key('one-seat-badge-${group.id}')),
    );
    final background = (box.decoration as BoxDecoration).color;
    final ink = text.style?.color;
    expect(background, const Color(0xFFF08A4B));
    expect(ink, const Color(0xFF161513));
    expect(_contrast(ink!, background!), greaterThanOrEqualTo(4.5));
  });

  testWidgets('sem o box, o selo marrom continua', (tester) async {
    final expired = _group(
      filled: 3,
      minimum: 4,
      closesAt: now.subtract(const Duration(hours: 1)),
    );
    await _pumpCard(tester, expired, now);
    expect(find.byKey(Key('one-seat-${expired.id}')), findsNothing);
    expect(find.text(OneSeatCall.button), findsNothing);
    expect(find.text(OneSeatCall.badge), findsOneWidget);

    final short = _group(filled: 2, minimum: 4);
    await _pumpCard(tester, short, now);
    expect(find.text('Faltam 2 para confirmar'), findsOneWidget);
    expect(find.text(OneSeatCall.badge), findsNothing);
    expect(find.text(OneSeatCall.button), findsNothing);
  });

  testWidgets('a faixa de vagas sem box mantém o selo', (tester) async {
    final group = _group(filled: 3, minimum: 4);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Brightness.light),
        home: Scaffold(body: GroupSeatFacts(group: group, compact: true)),
      ),
    );
    expect(find.text(OneSeatCall.badge), findsOneWidget);
    expect(find.byKey(Key('one-seat-${group.id}')), findsNothing);
  });

  test('a faixa de cashback não promete um percentual fechado', () {
    expect(
      checkoutCashbackLine(PublicRewardRules.fallback),
      'Esta reserva rende de 0,5% a 5% de cashback em pontos',
    );
  });

  testWidgets('o checkout não marca Pix nem cartão', (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var paid = 0;
    await tester.pumpWidget(
      ProviderScope(
        retry: noAutomaticRetry,
        overrides: [
          backendPlanProvider.overrideWithValue(planFor(AppMode.demo)),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () {
                  showPayShareSheet(
                    context: context,
                    amountCents: 9000,
                    reference: 'g',
                    availablePoints: 1800,
                    freeSessionQuote: const FreeSessionQuote.ready(9000),
                    onPay:
                        (
                          kind, {
                          savedCardId,
                          installments = 1,
                          expectedAmountCents,
                        }) async {
                          paid++;
                          return const ShareChargeView(
                            outcome: PaySheetOutcome.reserved,
                          );
                        },
                  );
                },
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pay-method-selected')), findsNothing);
    expect(find.byKey(const Key('pay-method-unset')), findsOneWidget);
    expect(find.text('3x de ${formatPrice(3000)} sem juros'), findsOneWidget);
    expect(
      find.text('Esta reserva rende de 0,5% a 5% de cashback em pontos'),
      findsOneWidget,
    );
    expect(
      find.text('Faltam 7.200 pts para jogar sua sala grátis'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(AppKeys.paySimulate));
    await tester.pumpAndSettle();
    expect(paid, 0);
    await tester.tap(find.byKey(AppKeys.payMethodPix));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pay-method-selected')), findsOneWidget);
  });

  test('próxima fuga usa salas reais que a pessoa não jogou', () {
    final played = _listing('jogada', 'Já joguei');
    final next = _listing('nova', 'Ainda não');
    final current = _listing('atual', 'Esta');
    final picks = nextEscapeRooms(
      rooms: [played, current, next],
      playedRoomIds: {'jogada'},
      skipRoomId: 'atual',
    );
    expect(picks.map((room) => room.roomId), ['nova']);
    expect(
      nextEscapeRooms(rooms: [played], playedRoomIds: {'jogada'}),
      isEmpty,
    );
  });

  test('próxima fuga leva asset oficial e URL assinada da sala', () {
    const asset = 'assets/demo/parceiros/minos/freak.jpg';
    const signed =
        'https://x.supabase.co/storage/v1/object/sign/room-photos/ninja.jpg?token=t';
    final local = nextEscapeRooms(
      rooms: [
        _listing('freak', 'Freak Circus', photoAssets: const [asset]),
      ],
      playedRoomIds: const {},
    );
    expect(local.single.coverAsset, asset);
    expect(local.single.coverUrl, isEmpty);

    final uploaded = nextEscapeRooms(
      rooms: [
        _listing('ninja', 'Missão Ninja', photoUrls: const [signed]),
      ],
      playedRoomIds: const {},
    );
    expect(uploaded.single.coverAsset, isEmpty);
    expect(uploaded.single.coverUrl, signed);
  });

  test('passaporte cala quando a flag está desligada', () {
    expect(passportProgressLine(PassportBook.closed), isNull);
    final ahead = PassportBook(
      enabled: true,
      distinctRooms: 2,
      nextRooms: 5,
      nextPoints: 500,
      stamps: const [],
      milestones: const [],
      gifts: const [],
    );
    expect(passportProgressLine(ahead), 'Faltam 3 salas para 500 pontos.');
    expect(
      passportProgressLine(
        const PassportBook(
          enabled: true,
          distinctRooms: 4,
          nextRooms: 5,
          nextPoints: 500,
          stamps: [],
          milestones: [],
          gifts: [],
        ),
      ),
      'Falta 1 sala para 500 pontos.',
    );
  });

  testWidgets('o destaque do passaporte usa o caderno, não um número fixo', (
    tester,
  ) async {
    final book = PassportBook(
      enabled: true,
      distinctRooms: 7,
      nextRooms: 10,
      nextPoints: 1000,
      stamps: const [],
      milestones: const [],
      gifts: const [],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PassportCalloutView(book: book)),
      ),
    );
    expect(find.text('Faltam 3 salas para 1.000 pontos.'), findsOneWidget);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: PassportCalloutView(book: PassportBook.closed)),
      ),
    );
    expect(find.byKey(const Key('passport-callout')), findsNothing);
  });

  testWidgets('o cartão de convite vira PNG com vaga real e a marca', (
    tester,
  ) async {
    final key = GlobalKey();
    final group = _group(filled: 1, minimum: 2, total: 2);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 360,
              child: RepaintBoundary(
                key: key,
                child: InviteCard(group: group, withPhoto: true),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('EscapeMatch'), findsOneWidget);
    expect(find.text('app.escapematch.com.br'), findsOneWidget);
    expect(find.text('1 vaga restante'), findsOneWidget);
    final bytes = await tester.runAsync(() => captureRepaintPng(key));
    expect(bytes, isNotNull);
    expect(bytes!.sublist(0, 8), [
      0x89,
      0x50,
      0x4E,
      0x47,
      0x0D,
      0x0A,
      0x1A,
      0x0A,
    ]);

    Uint8List? delivered;
    final published = await tester.runAsync(
      () => publishInvitePng(
        key: key,
        deliver: (png, filename) async {
          delivered = png;
          expect(filename, invitePngFilename);
          return true;
        },
      ),
    );
    expect(published, isTrue);
    expect(delivered, isNotNull);
    expect(delivered!.sublist(0, 8), bytes.sublist(0, 8));

    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showInviteSheet(context, group),
              child: const Text('convite'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('convite'));
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.inviteImage), findsOneWidget);
    expect(find.text('Compartilhar cartão'), findsOneWidget);
    expect(find.text('1 vaga restante'), findsOneWidget);
    expect(find.text('EscapeMatch'), findsWidgets);
  });
}

Future<void> _pumpCard(
  WidgetTester tester,
  Group group,
  DateTime now, {
  bool dense = false,
}) {
  return tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(Brightness.light),
      home: Scaffold(
        body: GroupCard(group: group, now: now, dense: dense, onTap: () {}),
      ),
    ),
  );
}

Group _group({
  required int filled,
  required int minimum,
  int total = 6,
  bool confirmed = false,
  DateTime? closesAt,
}) {
  final start = DateTime(2026, 12, 20, 19);
  return Group(
    id: 'g-$filled-$minimum',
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
    startsAt: start,
    filledSpots: filled,
    totalSpots: total,
    participants: [
      for (var i = 0; i < filled; i++)
        Participant(
          id: 'p$i',
          displayName: 'Pessoa $i',
          isCreator: i == 0,
          isLocalUser: false,
        ),
    ],
    priceCents: 9000,
    minimumSpots: minimum,
    confirmedAt: confirmed ? DateTime(2026, 12, 1) : null,
    closesAt: closesAt ?? DateTime(2026, 12, 19, 12),
    coverAsset: 'assets/images/rooms/aventura.jpg',
  );
}

RoomListing _listing(
  String id,
  String name, {
  List<String> photoAssets = const [],
  List<String> photoUrls = const [],
}) {
  return RoomListing(
    room: EscapeRoom(
      id: id,
      houseId: 'h',
      name: name,
      theme: 'Tema',
      category: RoomCategory.mystery,
      capacity: 6,
      durationMinutes: 60,
      difficulty: Difficulty.medium,
      priceCents: 8000,
      photoAssets: photoAssets,
      photoUrls: photoUrls,
    ),
    houseId: 'h',
    houseName: 'Casa',
    cityId: 'c',
    cityName: 'Curitiba',
  );
}

/// Razão WCAG entre duas cores opacas. O canal claro fica no numerador.
double _contrast(Color foreground, Color background) {
  final lighter = math.max(_luminance(foreground), _luminance(background));
  final darker = math.min(_luminance(foreground), _luminance(background));
  return (lighter + 0.05) / (darker + 0.05);
}

double _luminance(Color color) {
  double channel(double value) {
    return value <= 0.04045
        ? value / 12.92
        : math.pow((value + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * channel(color.r) +
      0.7152 * channel(color.g) +
      0.0722 * channel(color.b);
}
