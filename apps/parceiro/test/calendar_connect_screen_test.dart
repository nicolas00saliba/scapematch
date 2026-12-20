import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch_parceiro/features/partner/domain/room_calendar.dart';
import 'package:scapematch_parceiro/features/partner/data/calendar_sync_repository.dart';
import 'package:scapematch_parceiro/features/partner/presentation/calendar_connect_screen.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

void main() {
  testWidgets('mostra o caminho do Google e recusa endereço sem https', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_app(_sample()));
    await tester.pumpAndSettle();

    expect(find.text('Ninja Escape Room'), findsOneWidget);
    expect(find.text('A casa segue no sistema de sempre.'), findsOneWidget);
    expect(
      find.textContaining('Endereço secreto no formato iCal'),
      findsOneWidget,
    );
    expect(find.textContaining('Nada foi cancelado'), findsOneWidget);
    expect(find.byKey(PartnerKeys.calendarExportLink), findsOneWidget);

    await tester.enterText(
      find.byKey(PartnerKeys.calendarFeedField),
      'http://casa.example/agenda.ics',
    );
    await tester.ensureVisible(find.byKey(PartnerKeys.calendarConnectSubmit));
    await tester.tap(find.byKey(PartnerKeys.calendarConnectSubmit));
    await tester.pump();
    expect(find.byKey(PartnerKeys.calendarUrlError), findsOneWidget);
    expect(find.textContaining('https'), findsWidgets);
  });

  testWidgets('Offstation pede o código da sala e não publica atividade nova', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    CalendarConnectDraft? saved;
    await tester.pumpWidget(
      _app(
        CalendarConnectScreen(
          houseName: 'Puzzle Room Escape Game',
          live: true,
          rooms: const [
            CalendarRoomChoice(
              id: 'russia',
              name: 'Operação Rússia',
              durationMinutes: 60,
              accent: 0xFF0F4C4A,
            ),
          ],
          unmapped: const [
            CalendarUnmappedActivity(
              externalId: '388',
              title: 'Desafio Puzzle Room',
              fantasyName: 'puzzle-room-curitiba',
            ),
          ],
          onConnect: (draft, _) async {
            saved = draft;
            return RoomCalendarLink(
              id: 'conn',
              roomId: draft.roomId,
              provider: draft.provider,
              enabled: true,
              intervalMinutes: draft.intervalMinutes,
              importAllDay: draft.importAllDay,
              horizonDays: draft.horizonDays,
              hasSecret: false,
              hasExport: false,
              busyCount: 0,
              groupOverlapCount: 0,
              publicConfig: draft.publicConfig,
            );
          },
          onRotate: (_) async => 'https://example.invalid',
          onSync: (_) async {},
          onDisconnect: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Desafio Puzzle Room'), findsOneWidget);
    expect(find.textContaining('Nada foi publicado'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Offstation'));
    await tester.pumpAndSettle();
    expect(find.byKey(PartnerKeys.calendarOffstationName), findsOneWidget);
    await tester.tap(find.text('15 min'));
    await tester.pumpAndSettle();
    expect(find.text('5 min'), findsNothing);
    expect(find.text('30 min'), findsWidgets);
    await tester.tap(find.text('30 min').last);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(PartnerKeys.calendarOffstationName),
      'Puzzle Room',
    );
    await tester.enterText(find.byKey(PartnerKeys.calendarOffstationPk), '9');
    await tester.ensureVisible(find.byKey(PartnerKeys.calendarConnectSubmit));
    await tester.tap(find.byKey(PartnerKeys.calendarConnectSubmit));
    await tester.pump();
    expect(find.textContaining('nome da casa na Offstation'), findsOneWidget);
    expect(saved, isNull);

    await tester.enterText(
      find.byKey(PartnerKeys.calendarOffstationName),
      'puzzle-room-curitiba',
    );
    await tester.ensureVisible(find.byKey(PartnerKeys.calendarConnectSubmit));
    await tester.tap(find.byKey(PartnerKeys.calendarConnectSubmit));
    await tester.pumpAndSettle();
    expect(saved?.provider, 'offstation_adrena');
    expect(saved?.intervalMinutes, 30);
    expect(saved?.publicConfig['fantasyName'], 'puzzle-room-curitiba');
    expect(saved?.publicConfig['pkAdventure'], '9');
    expect(saved?.secret, isEmpty);
  });

  testWidgets('salva os prints da tela de conectar a agenda', (tester) async {
    if (Platform.environment['SCAPEMATCH_CALENDAR_SHOTS'] != '1') return;
    final dir = Directory('/opt/cursor/artifacts')..createSync(recursive: true);
    await tester.runAsync(_loadFonts);

    await _shot(
      tester,
      dir,
      'parceiro-agenda-conectar-celular.png',
      const Size(412, 915),
    );
    await _shot(
      tester,
      dir,
      'parceiro-agenda-conectar-largo.png',
      const Size(1200, 860),
    );
  });
}

Future<void> _shot(
  WidgetTester tester,
  Directory dir,
  String name,
  Size size,
) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(_app(_sample()));
  await tester.pumpAndSettle();
  expect(find.byKey(PartnerKeys.calendarConnectScreen), findsOneWidget);
  await tester.pump();
  final view = tester.binding.renderViews.first;
  // ignore: invalid_use_of_protected_member
  final layer = view.layer;
  expect(layer, isA<OffsetLayer>());
  final image = await tester.runAsync(
    () =>
        (layer! as OffsetLayer).toImage(Offset.zero & view.size, pixelRatio: 1),
  );
  final bytes = await tester.runAsync(
    () => image!.toByteData(format: ui.ImageByteFormat.png),
  );
  File('${dir.path}/$name').writeAsBytesSync(bytes!.buffer.asUint8List());
  image!.dispose();
}

Widget _app(CalendarConnectScreen screen) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildAppTheme(Brightness.light),
    home: screen,
  );
}

CalendarConnectScreen _sample() {
  return CalendarConnectScreen(
    houseName: 'Ninja Escape Room',
    live: true,
    rooms: [
      CalendarRoomChoice(
        id: 'missao',
        name: 'Missão Ninja',
        durationMinutes: 60,
        accent: 0xFF0F4C4A,
        link: RoomCalendarLink(
          id: 'conn-ninja',
          roomId: 'missao',
          provider: 'google_calendar',
          enabled: true,
          intervalMinutes: 15,
          importAllDay: false,
          horizonDays: 90,
          lastSyncedAt: DateTime.utc(2026, 12, 15, 21, 40),
          hasSecret: true,
          hasExport: true,
          busyCount: 6,
          groupOverlapCount: 1,
          exportUrl: 'https://eujlhicairvksvmssruz.supabase.co/functions/v1/calendar-feed?token=exemplo',
          upcoming: [
            CalendarBusySpan(
              startsAt: DateTime.utc(2026, 12, 15, 22),
              endsAt: DateTime.utc(2026, 12, 15, 23, 30),
            ),
          ],
        ),
      ),
      const CalendarRoomChoice(
        id: 'yakuza',
        name: 'Incriminados',
        durationMinutes: 60,
        accent: 0xFF9A4F24,
      ),
    ],
    onConnect: (_, _) async => throw StateError('não deve conectar'),
    onRotate: (_) async => 'https://example.invalid',
    onSync: (_) async {},
    onDisconnect: (_) async {},
  );
}

Future<void> _loadFonts() async {
  const dir =
      '/home/ubuntu/flutter-sdk/flutter/bin/cache/artifacts/material_fonts';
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
