import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/groups/domain/attendance.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/domain/participant.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';
import 'package:scapematch/features/groups/presentation/my_group_card.dart';

const _photo =
    'https://x.supabase.co/storage/v1/object/sign/room-photos/freak.jpg?token=t';
const _theme = 'assets/images/news/terror.jpg';
const _asset = 'assets/demo/parceiros/minos/freak.jpg';

void main() {
  test('a capa de Meus grupos ignora tema e aceita asset oficial ou https', () {
    expect(myGroupRoomPhoto(_group()), isEmpty);
    expect(myGroupRoomPhoto(_group(photoUrls: const [_theme])), isEmpty);
    expect(myGroupRoomPhoto(_group(coverAsset: _theme)), isEmpty);
    expect(myGroupRoomPhoto(_group(photoUrls: const [_theme, _photo])), _photo);
    expect(myGroupRoomPhoto(_group(photoUrls: const [_asset])), _asset);
    expect(myGroupRoomPhoto(_group(photoAssets: const [_asset])), _asset);
    expect(myGroupRoomPhoto(_group(coverAsset: _asset)), _asset);
  });

  test('grupo aberto com Pix pago não diz que ninguém reservou', () {
    expect(
      GroupMessages.shareProgress(
        closed: false,
        paid: 2,
        reserved: 0,
        seated: 2,
      ),
      '2 de 2 pagaram',
    );
    expect(
      GroupMessages.shareProgress(
        closed: false,
        paid: 1,
        reserved: 1,
        seated: 2,
      ),
      '2 de 2 reservaram',
    );
    expect(
      GroupMessages.shareProgress(
        closed: false,
        paid: 0,
        reserved: 2,
        seated: 2,
      ),
      '2 de 2 reservaram',
    );
    expect(
      GroupMessages.shareProgress(
        closed: false,
        paid: 0,
        reserved: 0,
        seated: 2,
      ),
      'Ninguém reservou ainda',
    );
    expect(
      GroupMessages.shareProgress(
        closed: true,
        paid: 2,
        reserved: 0,
        seated: 2,
      ),
      '2 de 2 pagaram',
    );
    expect(
      GroupMessages.shareProgress(
        closed: true,
        paid: 0,
        reserved: 2,
        seated: 2,
      ),
      '2 de 2 reservaram',
    );
  });

  testWidgets('sem foto real o card usa o placeholder, não a imagem de tema', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_card(_group(coverAsset: _theme))));

    expect(find.byType(Image), findsNothing);
    expect(
      find.byKey(const Key('my-group-cover-fallback-freak')),
      findsOneWidget,
    );
    final icon = tester.widget<Icon>(find.byIcon(Icons.meeting_room));
    expect(icon.color, myGroupPlaceholderIcon);
    final fill = tester.widget<ColoredBox>(
      find.byKey(const Key('my-group-cover-fallback-freak')),
    );
    expect(fill.color, myGroupPlaceholderFill);
    expect(find.text(_theme), findsNothing);
  });

  testWidgets('a foto assets da sala parceira entra no card de Meus grupos', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        SizedBox(
          width: 360,
          child: _card(_group(photoAssets: const [_asset], coverAsset: _asset)),
        ),
      ),
    );

    final image = tester.widget<Image>(find.byType(Image));
    expect(image.fit, BoxFit.cover);
    expect(image.image, isA<AssetImage>());
    expect((image.image as AssetImage).assetName, _asset);
    expect(
      find.byKey(const Key('my-group-cover-fallback-freak')),
      findsNothing,
    );
  });

  testWidgets('a foto https da sala entra com BoxFit.cover e cantos do card', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        SizedBox(
          width: 360,
          child: _card(_group(photoUrls: const [_photo], coverAsset: _theme)),
        ),
      ),
    );

    final image = tester.widget<Image>(find.byType(Image));
    expect(image.fit, BoxFit.cover);
    expect(image.image, isA<NetworkImage>());
    expect((image.image as NetworkImage).url, _photo);
    expect(image.image, isNot(isA<AssetImage>()));
    expect(
      find.byKey(const Key('my-group-cover-fallback-freak')),
      findsNothing,
    );

    final clip = tester.widget<ClipRRect>(find.byType(ClipRRect));
    expect(
      clip.borderRadius,
      const BorderRadius.vertical(top: Radius.circular(24)),
    );
    expect(
      tester.getSize(find.byKey(const Key('my-group-cover-freak'))).height,
      closeTo(360 * 9 / 16, 0.1),
    );
  });

  testWidgets('no desktop a capa não estica além de 200', (tester) async {
    await tester.pumpWidget(_app(SizedBox(width: 800, child: _card(_group()))));
    expect(
      tester.getSize(find.byKey(const Key('my-group-cover-freak'))).height,
      200,
    );
  });

  testWidgets('o botão da casa tem borda própria e não abre o card', (
    tester,
  ) async {
    var cardTaps = 0;
    var houseTaps = 0;
    await tester.pumpWidget(
      _app(
        SizedBox(
          width: 800,
          child: _card(
            _group(),
            onTap: () => cardTaps++,
            onHouse: () => houseTaps++,
          ),
        ),
      ),
    );

    final houseKey = AppKeys.houseLink('meus-freak', 'minos');
    final box = tester.widget<DecoratedBox>(find.byKey(houseKey));
    final decoration = box.decoration as BoxDecoration;
    final border = decoration.border! as Border;
    expect(border.top.width, 1.5);
    expect(border.top.color, const Color(0xFF0F4C4A));
    expect(decoration.color, const Color(0xFFE7E1D6));

    final chip = tester.getSize(find.byKey(houseKey));
    final card = tester.getSize(find.byKey(AppKeys.groupCard('freak')));
    expect(chip.width, lessThan(card.width - 24));
    expect(chip.height, greaterThanOrEqualTo(48));

    await tester.tap(find.byKey(houseKey));
    await tester.pump();
    expect(houseTaps, 1);
    expect(cardTaps, 0);

    await tester.tap(find.text('Freak Circus'));
    await tester.pump();
    expect(cardTaps, 1);
    expect(houseTaps, 1);
  });

  testWidgets('dois pagos não mostram que ninguém reservou', (tester) async {
    final group = _group();
    expect(group.isFull, isFalse);
    expect(group.paidSeats, 2);
    expect(group.reservedSeats, 0);

    await tester.pumpWidget(
      _app(_card(group, member: group.participants.first)),
    );

    expect(find.text('2 de 2 pagaram'), findsOneWidget);
    expect(find.text('Sua parte está paga'), findsOneWidget);
    expect(find.text('Presença confirmada'), findsOneWidget);
    expect(find.text('Ninguém reservou ainda'), findsNothing);
  });

  testWidgets('sem pagamento o card continua dizendo que ninguém reservou', (
    tester,
  ) async {
    final waiting = Participant(
      id: 'm1',
      userId: 'eu',
      displayName: 'Eu',
      isCreator: true,
      isLocalUser: true,
      attendance: AttendanceStatus.joined,
      payment: PaymentStatus.pending,
    );
    await tester.pumpWidget(
      _app(_card(_group(participants: [waiting]), member: waiting)),
    );
    expect(find.text('Ninguém reservou ainda'), findsOneWidget);
    expect(find.text('Sua parte está pendente'), findsOneWidget);
  });
}

Group _group({
  List<String> photoUrls = const [],
  List<String> photoAssets = const [],
  String coverAsset = '',
  List<Participant>? participants,
}) {
  return Group(
    id: 'freak',
    cityId: 'cwb',
    cityName: 'Curitiba',
    houseId: 'minos',
    houseName: 'Minos Escape Room',
    neighborhood: 'Centro',
    roomId: 'freak-circus',
    roomName: 'Freak Circus',
    roomTheme: 'Terror',
    roomCapacity: 8,
    durationMinutes: 60,
    difficulty: Difficulty.hard,
    slotId: 'slot',
    startsAt: DateTime(2026, 12, 20, 16),
    filledSpots: 2,
    totalSpots: 6,
    participants:
        participants ??
        [
          Participant(
            id: 'm1',
            userId: 'eu',
            displayName: 'Eu',
            isCreator: true,
            isLocalUser: true,
            attendance: AttendanceStatus.confirmed,
            payment: PaymentStatus.paid,
          ),
          Participant(
            id: 'm2',
            userId: 'outro',
            displayName: 'Outro',
            isCreator: false,
            isLocalUser: false,
            attendance: AttendanceStatus.confirmed,
            payment: PaymentStatus.paid,
          ),
        ],
    priceCents: 12000,
    minimumSpots: 4,
    coverAsset: coverAsset,
    photoAssets: photoAssets,
    photoUrls: photoUrls,
  );
}

Widget _card(
  Group group, {
  Participant? member,
  VoidCallback? onTap,
  VoidCallback? onHouse,
}) {
  return MyGroupCard(
    group: group,
    member: member ?? group.participants.first,
    onTap: onTap ?? () {},
    onInvite: () {},
    onHouse: onHouse ?? () {},
  );
}

Widget _app(Widget child) {
  return MaterialApp(
    theme: buildAppTheme(Brightness.light),
    home: Scaffold(body: Center(child: child)),
  );
}
