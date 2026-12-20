import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/retry.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/features/catalog/domain/room_category.dart';
import 'package:scapematch/features/catalog/domain/room_picture.dart';
import 'package:scapematch_parceiro/features/partner/data/partner_repository.dart';
import 'package:scapematch_parceiro/features/partner/data/photo_picker.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_snapshot.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_room_form.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_session.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

const _room = EscapeRoom(
  id: 'sala-1',
  houseId: 'casa-1',
  name: 'Izakaya',
  theme: 'Um bar japonês cheio de lanternas.',
  category: RoomCategory.mystery,
  capacity: 6,
  durationMinutes: 60,
  difficulty: Difficulty.medium,
  priceCents: 10000,
  minimumPlayers: 2,
);

class _Save {
  _Save({
    required this.verticalArtBytes,
    required this.clearVerticalArt,
    required this.syncVerticalArt,
  });

  final Uint8List? verticalArtBytes;
  final bool clearVerticalArt;
  final bool syncVerticalArt;
}

class _Desk implements PartnerDesk {
  final saves = <_Save>[];

  @override
  Future<List<RoomPicture>> loadRoomPhotos({
    required String houseId,
    required String roomId,
  }) async => const [];

  @override
  Future<Uint8List?> loadVerticalArt({
    required String houseId,
    required String roomId,
  }) async => null;

  @override
  Future<RoomSave> saveRoom({
    required String houseId,
    String? roomId,
    required String name,
    required Difficulty difficulty,
    required int durationMinutes,
    required int minimumPlayers,
    required int capacity,
    required int priceCents,
    required int accent,
    String theme = '',
    RoomCategory? category,
    List<RoomPicture>? pictures,
    bool syncPhotos = true,
    Uint8List? verticalArtBytes,
    bool clearVerticalArt = false,
    bool syncVerticalArt = true,
  }) async {
    saves.add(
      _Save(
        verticalArtBytes: verticalArtBytes,
        clearVerticalArt: clearVerticalArt,
        syncVerticalArt: syncVerticalArt,
      ),
    );
    return RoomSave(roomId: roomId ?? 'nova');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _BytesPicker implements PhotoPicker {
  const _BytesPicker(this.photos);

  final List<Uint8List> photos;

  @override
  Future<RoomPhotoPick> pick() async => RoomPhotoPick(photos);
}

void main() {
  testWidgets('formulário mostra o campo e a prévia 112×317 da arte vertical', (
    tester,
  ) async {
    final desk = _Desk();
    await _pump(tester, desk);
    expect(find.byKey(PartnerKeys.roomVerticalArt), findsOneWidget);
    expect(find.text(PartnerMessages.roomVerticalArt), findsOneWidget);
    expect(find.text(PartnerMessages.roomVerticalArtBody), findsOneWidget);
    final preview = tester.getSize(find.byKey(PartnerKeys.roomVerticalPreview));
    expect(preview.width, 112);
    expect(preview.height, 317);
    expect(find.text(PartnerMessages.roomVerticalArtEmpty), findsOneWidget);
  });

  testWidgets('enviar arte vertical grava os bytes no salvar', (tester) async {
    final bytes = (await tester.runAsync(_png))!;
    final desk = _Desk();
    await _pump(tester, desk, pickerBytes: [bytes]);
    await tester.ensureVisible(find.byKey(PartnerKeys.roomVerticalAdd));
    await tester.tap(find.byKey(PartnerKeys.roomVerticalAdd));
    await tester.pumpAndSettle();
    expect(find.byKey(PartnerKeys.roomVerticalRemove), findsOneWidget);

    await tester.ensureVisible(find.byKey(PartnerKeys.agendaSaveRoom));
    await tester.tap(find.byKey(PartnerKeys.agendaSaveRoom));
    await tester.pumpAndSettle();
    expect(desk.saves, hasLength(1));
    expect(desk.saves.single.syncVerticalArt, isTrue);
    expect(desk.saves.single.clearVerticalArt, isFalse);
    expect(desk.saves.single.verticalArtBytes, bytes);
  });
}

Future<void> _pump(
  WidgetTester tester,
  _Desk desk, {
  List<Uint8List>? pickerBytes,
}) async {
  tester.view.physicalSize = const Size(480, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      retry: noAutomaticRetry,
      overrides: [
        partnerRepositoryProvider.overrideWithValue(desk),
        if (pickerBytes != null)
          photoPickerProvider.overrideWithValue(_BytesPicker(pickerBytes)),
      ],
      child: MaterialApp(
        theme: buildAppTheme(Brightness.light),
        locale: const Locale('pt', 'BR'),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          body: PartnerRoomForm(snapshot: _snapshot, room: _room),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

final _snapshot = PartnerSnapshot(
  house: EscapeHouse(
    id: 'casa-1',
    cityId: 'curitiba',
    name: 'Casa da Foto',
    neighborhood: 'Centro',
    latitude: -25.4,
    longitude: -49.2,
    receivesPayments: true,
  ),
  now: DateTime(2026, 12, 8, 12),
  grossCents: 0,
  commissionCents: 0,
  netCents: 0,
  reservedCents: 0,
  lines: [],
  moneyByGroup: {},
  groups: [],
  rooms: [],
  slotsByRoom: {},
  absenceCounts: {},
  absenceMarks: {},
  standings: {},
  invoices: [],
  fiscal: demoHouseFiscal,
);

Future<Uint8List> _png() async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    const ui.Rect.fromLTWH(0, 0, 72, 128),
    ui.Paint()..color = const ui.Color(0xFF0F4C4A),
  );
  final image = await recorder.endRecording().toImage(72, 128);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}
