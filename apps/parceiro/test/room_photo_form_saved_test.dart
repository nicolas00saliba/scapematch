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
import 'package:scapematch_parceiro/features/partner/data/room_photo_sync.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_snapshot.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_room_form.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_room_photos.dart';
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
  _Save({required this.syncPhotos, required this.pictures});

  final bool syncPhotos;
  final List<RoomPicture> pictures;
}

class _Desk implements PartnerDesk {
  _Desk({List<RoomPicture> saved = const [], this.failLoad = false})
    : saved = [...saved];

  final List<RoomPicture> saved;
  final bool failLoad;

  /// Quantos próximos salvamentos devolvem "a sala foi salva, mas a foto não
  /// entrou" (falha parcial das fotos).
  int partialFailures = 0;
  void Function()? onPartialFailure;
  final saves = <_Save>[];

  @override
  Future<List<RoomPicture>> loadRoomPhotos({
    required String houseId,
    required String roomId,
  }) async {
    if (failLoad) throw StateError('sem rede');
    return saved;
  }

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
    saves.add(_Save(syncPhotos: syncPhotos, pictures: pictures ?? const []));
    if (partialFailures > 0) {
      partialFailures--;
      onPartialFailure?.call();
      return RoomSave(
        error: PartnerMessages.roomSavedWithoutPhoto,
        roomId: roomId ?? 'nova',
      );
    }
    return RoomSave(roomId: roomId ?? 'nova');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<Uint8List> _png() async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    const ui.Rect.fromLTWH(0, 0, 40, 30),
    ui.Paint()..color = const ui.Color(0xFFB00020),
  );
  final image = await recorder.endRecording().toImage(40, 30);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

class _BytesPicker implements PhotoPicker {
  const _BytesPicker(this.photos);

  final List<Uint8List> photos;

  @override
  Future<RoomPhotoPick> pick() async => RoomPhotoPick(photos);
}

Future<void> _pump(
  WidgetTester tester,
  _Desk desk, {
  EscapeRoom? room,
  List<Uint8List>? pickerBytes,
}) async {
  tester.view.physicalSize = const Size(480, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.runAsync(() async {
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
          body: PartnerRoomForm(snapshot: _snapshot(), room: room),
        ),
      ),
    ),
  );
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
  await tester.pumpAndSettle();
}

PartnerSnapshot _snapshot() {
  return PartnerSnapshot(
    house: const EscapeHouse(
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
    lines: const [],
    moneyByGroup: const {},
    groups: const [],
    rooms: const [],
    slotsByRoom: const {},
    absenceCounts: const {},
    absenceMarks: const {},
    standings: const {},
    invoices: const [],
    fiscal: demoHouseFiscal,
  );
}

Future<void> _save(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(PartnerKeys.agendaSaveRoom));
  await tester.runAsync(() async {
    await tester.tap(find.byKey(PartnerKeys.agendaSaveRoom));
    await Future<void>.delayed(const Duration(seconds: 2));
  });
  await tester.pumpAndSettle();
}

List<RoomPhotoDraft> _drafts(WidgetTester tester) {
  return tester.widget<RoomPhotoStudio>(find.byType(RoomPhotoStudio)).photos;
}

void main() {
  testWidgets('editar sala mostra a foto já salva e salvar não sobe de novo', (
    tester,
  ) async {
    final bytes = (await tester.runAsync(_png))!;
    final desk = _Desk(
      saved: [
        RoomPicture(
          id: 'saved-linha-1',
          source: bytes,
          frames: const {},
          storagePath: 'casa-1/sala-1/pic-1.jpg',
          storageRowId: 'linha-1',
        ),
      ],
    );
    await _pump(tester, desk, room: _room);

    final drafts = _drafts(tester);
    expect(drafts, hasLength(1));
    expect(drafts.single.storedRowId, 'linha-1');
    expect(find.byKey(PartnerKeys.roomPhotosNotLoaded), findsNothing);

    await _save(tester);

    expect(desk.saves, hasLength(1));
    expect(desk.saves.single.syncPhotos, isTrue);
    final picture = desk.saves.single.pictures.single;
    expect(picture.storageRowId, 'linha-1');
    expect(picture.storagePath, 'casa-1/sala-1/pic-1.jpg');
  });

  testWidgets('se as fotos salvas não carregam, salvar não mexe nelas', (
    tester,
  ) async {
    final desk = _Desk(failLoad: true);
    await _pump(tester, desk, room: _room);

    expect(find.byKey(PartnerKeys.roomPhotosNotLoaded), findsOneWidget);
    expect(find.text(PartnerMessages.roomPhotosNotLoaded), findsOneWidget);

    await _save(tester);

    expect(desk.saves.single.syncPhotos, isFalse);
  });

  testWidgets('sala nova salva as fotos do formulário', (tester) async {
    final desk = _Desk(failLoad: true);
    await _pump(tester, desk);

    expect(find.byKey(PartnerKeys.roomPhotosNotLoaded), findsNothing);
    await _save(tester);

    expect(desk.saves.single.syncPhotos, isTrue);
  });

  testWidgets('salvar → falha parcial → salvar de novo não duplica', (
    tester,
  ) async {
    final bytes = (await tester.runAsync(_png))!;
    final desk = _Desk()..partialFailures = 1;
    await _pump(tester, desk, pickerBytes: [bytes]);
    await tester.enterText(find.byKey(PartnerKeys.agendaRoomName), 'Izakaya');

    await tester.ensureVisible(find.byKey(PartnerKeys.roomAddPhotos));
    await tester.tap(find.byKey(PartnerKeys.roomAddPhotos));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(_drafts(tester), hasLength(1));
    final draftId = _drafts(tester).single.id;
    expect(_drafts(tester).single.storedRowId, isNull);

    // Primeiro salvar: a foto nova já foi gravada no banco, mas o sync
    // falhou depois (roomSavedWithoutPhoto) e o formulário continua aberto.
    desk.onPartialFailure = () {
      desk.saved.add(
        RoomPicture(
          id: 'saved-linha-9',
          source: bytes,
          frames: const {},
          storagePath: roomPhotoObjectPath('casa-1', 'nova', draftId),
          storageRowId: 'linha-9',
        ),
      );
    };
    await _save(tester);
    expect(desk.saves, hasLength(1));
    expect(desk.saves.single.pictures.single.storageRowId, isNull);
    expect(find.text(PartnerMessages.roomSavedWithoutPhoto), findsOneWidget);

    // Depois do erro, o formulário releu as fotos e marcou o rascunho.
    expect(_drafts(tester).single.storedRowId, 'linha-9');

    // Segundo salvar: manda a foto com a linha gravada, não como nova.
    await _save(tester);
    expect(desk.saves, hasLength(2));
    final second = desk.saves.last.pictures.single;
    expect(second.storageRowId, 'linha-9');
    expect(second.storagePath, roomPhotoObjectPath('casa-1', 'nova', draftId));
    expect(desk.saves.last.syncPhotos, isTrue);
  });
}
