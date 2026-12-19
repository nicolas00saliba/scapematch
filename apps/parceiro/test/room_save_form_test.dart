import 'dart:async';
import 'dart:typed_data';

import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/retry.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/catalog/domain/room_category.dart';
import 'package:scapematch/features/catalog/domain/room_picture.dart';
import 'package:scapematch/features/catalog/domain/time_slot.dart';
import 'package:scapematch_parceiro/features/partner/data/partner_repository.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_snapshot.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_room_form.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_session.dart';
import 'package:scapematch_parceiro/partner_keys.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

void main() {
  testWidgets('erro ao salvar reabilita o botão e avisa', (tester) async {
    final gate = Completer<void>();
    final reports = <Object>[];
    final desk = _Desk((roomId) async {
      await gate.future;
      throw const PostgrestException(
        message: 'value "4287248971" is out of range for type integer',
        code: '22003',
      );
    });
    await _pump(tester, desk, reports);

    await tester.ensureVisible(find.byKey(PartnerKeys.agendaSaveRoom));
    await tester.tap(find.byKey(PartnerKeys.agendaSaveRoom));
    await tester.pump();
    expect(_saveButton(tester).onPressed, isNull);

    gate.complete();
    await tester.pumpAndSettle();

    expect(find.text(PartnerMessages.saveRoomFailed), findsOneWidget);
    expect(_saveButton(tester).onPressed, isNotNull);
    expect(reports, hasLength(1));
    expect(reports.single, isA<PostgrestException>());
    expect(tester.takeException(), isNull);
  });

  testWidgets('foto que falha não cria outra sala no próximo salvar', (
    tester,
  ) async {
    final seen = <String?>[];
    final desk = _Desk((roomId) async {
      seen.add(roomId);
      if (roomId == null) {
        return const RoomSave(
          error: PartnerMessages.roomSavedWithoutPhoto,
          roomId: 'room-criada',
        );
      }
      return RoomSave(roomId: roomId);
    });
    await _pump(tester, desk, [], pushed: true);

    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(PartnerKeys.agendaSaveRoom));
    await tester.tap(find.byKey(PartnerKeys.agendaSaveRoom));
    await tester.pumpAndSettle();

    expect(find.text(PartnerMessages.roomSavedWithoutPhoto), findsOneWidget);
    expect(_saveButton(tester).onPressed, isNotNull);

    await tester.ensureVisible(find.byKey(PartnerKeys.agendaSaveRoom));
    await tester.tap(find.byKey(PartnerKeys.agendaSaveRoom));
    await tester.pumpAndSettle();

    expect(seen, [null, 'room-criada']);
    expect(seen.where((id) => id == null), hasLength(1));
    expect(find.text('abrir'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

FilledButton _saveButton(WidgetTester tester) {
  return tester.widget<FilledButton>(find.byKey(PartnerKeys.agendaSaveRoom));
}

Future<void> _pump(
  WidgetTester tester,
  PartnerDesk desk,
  List<Object> reports, {
  bool pushed = false,
}) async {
  tester.view.physicalSize = const Size(480, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final form = Scaffold(body: PartnerRoomForm(snapshot: _snapshot()));
  await tester.pumpWidget(
    ProviderScope(
      retry: noAutomaticRetry,
      overrides: [
        partnerRepositoryProvider.overrideWithValue(desk),
        roomSaveFailureReportProvider.overrideWithValue((
          error,
          stackTrace,
        ) async {
          reports.add(error);
        }),
      ],
      child: MaterialApp(
        theme: buildAppTheme(Brightness.light),
        locale: const Locale('pt', 'BR'),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: pushed
            ? Scaffold(
                body: Builder(
                  builder: (context) {
                    return TextButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(builder: (context) => form),
                        );
                      },
                      child: const Text('abrir'),
                    );
                  },
                ),
              )
            : form,
      ),
    ),
  );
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

class _Desk implements PartnerDesk {
  _Desk(this.onSave);

  final Future<RoomSave> Function(String? roomId) onSave;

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
  }) {
    return onSave(roomId);
  }

  @override
  Future<Uint8List?> loadVerticalArt({
    required String houseId,
    required String roomId,
  }) async => null;

  @override
  Future<List<RoomPicture>> loadRoomPhotos({
    required String houseId,
    required String roomId,
  }) async => const [];

  @override
  Future<PartnerSnapshot> load(
    String houseId, {
    VenueFiscalProfile fiscal = demoHouseFiscal,
  }) => throw UnimplementedError();

  @override
  Future<AbsenceMark> markAbsence({
    required String houseId,
    required String groupId,
    required String playerId,
  }) => throw UnimplementedError();

  @override
  Future<SessionCheckin> confirmAttendance({
    required String houseId,
    required String groupId,
    required String playerId,
  }) => throw UnimplementedError();

  @override
  Future<String?> updatePrice({
    required String roomId,
    required int priceCents,
  }) => throw UnimplementedError();

  @override
  Future<TimeSlot> addSlot({
    required String roomId,
    required DateTime startsAt,
  }) => throw UnimplementedError();

  @override
  Future<String?> removeSlot({
    required String roomId,
    required String slotId,
  }) => throw UnimplementedError();

  @override
  Future<String?> openSession({
    required String houseId,
    required String roomId,
    required DateTime startsAt,
    required int priceCents,
  }) => throw UnimplementedError();

  @override
  Future<String?> cancelSession({
    required String houseId,
    required String groupId,
    required String reason,
  }) => throw UnimplementedError();

  @override
  Future<int?> previewGuestRefund({
    required String groupId,
    required String memberId,
  }) => throw UnimplementedError();

  @override
  Future<String?> cancelGuest({
    required String houseId,
    required String groupId,
    required String memberId,
  }) => throw UnimplementedError();

  @override
  Future<CheckinRedeemResult> redeemCheckin({
    required String houseId,
    required String code,
  }) => throw UnimplementedError();

  @override
  Future<String?> recordSessionRecap({
    required String houseId,
    required String groupId,
    required int elapsedSeconds,
    required bool escaped,
    Uint8List? photoJpeg,
  }) => throw UnimplementedError();

  @override
  Future<SessionRecapDraft?> loadSessionRecap({
    required String houseId,
    required String groupId,
  }) => throw UnimplementedError();

  @override
  Future<String?> clearSessionPhoto({
    required String houseId,
    required String groupId,
  }) => throw UnimplementedError();

  @override
  Future<String?> saveVenueCover({
    required String houseId,
    required Uint8List jpeg,
  }) => throw UnimplementedError();

  @override
  Future<String?> clearVenueCover({required String houseId}) =>
      throw UnimplementedError();

  @override
  Future<Uint8List?> loadVenueCoverBytes({required String houseId}) =>
      throw UnimplementedError();
}
