import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/groups/domain/checkin_pass.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/domain/participant.dart';
import 'package:scapematch/features/groups/presentation/checkin_pass_card.dart';

void main() {
  testWidgets('o ingresso mostra o QR, o código curto e o resultado', (
    tester,
  ) async {
    final token = 'ab' * 32;
    final pass = CheckinPass(
      status: CheckinPassStatus.checkedIn,
      payload: 'EM1.$token',
      shortCode: 'AB23CD45',
      checkedIn: true,
      elapsedSeconds: (45 * 60) + 22,
      escaped: true,
    );
    tester.view.physicalSize = const Size(900, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_app(pass));

    expect(find.text('Apresente este código na casa para fazer o check-in.'), findsOneWidget);
    expect(find.text('AB23CD45'), findsOneWidget);
    expect(find.text('Check-in feito'), findsOneWidget);
    expect(find.text('45m 22s'), findsOneWidget);
    expect(find.text('Escapou'), findsOneWidget);
    expect(find.text('Sala do QR'), findsOneWidget);
    expect(find.byKey(AppKeys.checkinQr), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);

    await tester.ensureVisible(find.byKey(AppKeys.checkinDownload));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(AppKeys.checkinDownload));
    await tester.pump();
    expect(find.text('Não consegui baixar a lembrança neste aparelho.'), findsOneWidget);
  });

  testWidgets('foto que não abre some sem ícone quebrado', (tester) async {
    tester.view.physicalSize = const Size(900, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final pass = CheckinPass(
      status: CheckinPassStatus.checkedIn,
      payload: 'EM1.${'cd' * 32}',
      shortCode: 'CD45EF67',
      checkedIn: true,
      elapsedSeconds: 90,
      escaped: false,
      photoBytes: Uint8List.fromList(const [1, 2, 3, 4]),
    );
    await tester.pumpWidget(_app(pass));
    await tester.pump();
    await tester.pump();
    expect(find.text('Foto do grupo'), findsNothing);
    expect(find.byIcon(Icons.broken_image_outlined), findsNothing);
    expect(find.text('Não escapou'), findsOneWidget);
  });

  testWidgets('ingresso estornado não mostra o QR', (tester) async {
    const pass = CheckinPass(status: CheckinPassStatus.refunded);
    await tester.pumpWidget(_app(pass));
    expect(find.byKey(AppKeys.checkinQr), findsNothing);
    expect(find.text('Reserva estornada'), findsOneWidget);
  });
}

Widget _app(CheckinPass pass) {
  return MaterialApp(
    home: Scaffold(
      body: ListView(
        children: [
          CheckinPassView(group: _group(), seat: _seat(), pass: pass),
        ],
      ),
    ),
  );
}

Participant _seat() {
  return const Participant(
    id: 'ana',
    displayName: 'Ana',
    isCreator: true,
    isLocalUser: true,
  );
}

Group _group() {
  return Group(
    id: 'grupo',
    cityId: 'curitiba',
    cityName: 'Curitiba',
    houseId: 'casa',
    houseName: 'Casa do Check-in',
    neighborhood: 'Centro',
    roomId: 'sala',
    roomName: 'Sala do QR',
    roomTheme: '',
    roomCapacity: 6,
    durationMinutes: 60,
    difficulty: Difficulty.medium,
    slotId: 'slot',
    startsAt: DateTime.utc(2026, 12, 18, 19),
    filledSpots: 2,
    totalSpots: 4,
    participants: [_seat()],
    priceCents: 9000,
  );
}
