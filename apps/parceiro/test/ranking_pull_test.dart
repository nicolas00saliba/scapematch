import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/retry.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/features/catalog/data/room_photo_urls.dart';
import 'package:scapematch/features/catalog/data/venue_cover_urls.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/features/catalog/domain/room_category.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/providers/repositories.dart';
import 'package:scapematch_parceiro/features/partner/data/room_time_gateway.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_account.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_snapshot.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_ranking_screen.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_session.dart';

EscapeRoom _room(String id, String name) => EscapeRoom(
  id: id,
  houseId: 'casa-1',
  name: name,
  theme: 'Mistério',
  category: RoomCategory.mystery,
  capacity: 6,
  durationMinutes: 60,
  difficulty: Difficulty.medium,
  priceCents: 10000,
);

Group _group(String id, String roomId, String roomName) => Group(
  id: id,
  cityId: 'curitiba',
  cityName: 'Curitiba',
  houseId: 'casa-1',
  houseName: 'Casa',
  neighborhood: 'Centro',
  roomId: roomId,
  roomName: roomName,
  roomTheme: 'Mistério',
  roomCapacity: 6,
  durationMinutes: 60,
  difficulty: Difficulty.medium,
  slotId: 'slot-$id',
  startsAt: DateTime(2026, 12, 8, 10),
  filledSpots: 2,
  totalSpots: 6,
  participants: const [],
  priceCents: 10000,
);

PartnerSnapshot _snapshot({bool reversed = false}) => PartnerSnapshot(
  house: const EscapeHouse(
    id: 'casa-1',
    cityId: 'curitiba',
    name: 'Casa',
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
  rooms: reversed
      ? [_room('sala-a', 'Sala A')]
      : [_room('sala-a', 'Sala A'), _room('sala-b', 'Sala B')],
  groups: reversed
      ? [_group('g2', 'sala-b', 'Sala B'), _group('g1', 'sala-a', 'Sala A')]
      : [_group('g1', 'sala-a', 'Sala A'), _group('g2', 'sala-b', 'Sala B')],
  slotsByRoom: const {},
  absenceCounts: const {},
  absenceMarks: const {},
  standings: const {},
  invoices: const [],
  fiscal: demoHouseFiscal,
);

PartnerSnapshot _desk() {
  deskLoads += 1;
  return _snapshot(reversed: deskLoads > 1);
}

int deskLoads = 0;

class _FixedSession extends PartnerSessionController {
  @override
  PartnerAccount? build() => const PartnerAccount(
    email: 'casa@exemplo.com',
    houseId: 'casa-1',
    houseName: 'Casa',
    userId: 'user-1',
    venueStatus: 'approved',
  );
}

class _CountingGateway extends MemoryPartnerRoomTimeGateway {
  int reads = 0;
  @override
  Future<VenueTimePrefs> prefs(String venueId) {
    reads += 1;
    return super.prefs(venueId);
  }
}

void main() {
  testWidgets(
    'ranking: puxar não apaga a sala escolhida nem o tempo digitado',
    (tester) async {
      tester.view.physicalSize = const Size(420, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final previous = scapeUsesLiveBackend;
      scapeUsesLiveBackend = true;
      addTearDown(() => scapeUsesLiveBackend = previous);

      final gateway = _CountingGateway();
      await tester.pumpWidget(
        ProviderScope(
          retry: noAutomaticRetry,
          overrides: [
            roomTimeRankingEnabledProvider.overrideWith((ref) async => true),
            partnerSessionProvider.overrideWith(_FixedSession.new),
            partnerRoomTimeGatewayProvider.overrideWithValue(gateway),
            partnerDeskProvider.overrideWith((ref) => _desk()),
            roomPhotoUrlsProvider.overrideWithValue(
              RoomPhotoUrls(
                readRows: (_) async => const [],
                sign: (_, _) async => const {},
              ),
            ),
            venueCoverUrlsProvider.overrideWithValue(
              VenueCoverUrls(sign: (_, _) async => const {}),
            ),
          ],
          child: MaterialApp(
            theme: buildAppTheme(Brightness.light),
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [Locale('pt', 'BR')],
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) {
                  final desk = ref.watch(partnerDeskProvider);
                  final snapshot = desk.value ?? _snapshot();
                  return PartnerRankingSection(snapshot: snapshot);
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Escolhe a segunda sala.
      await tester.tap(find.byKey(const Key('partner-ranking-room')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sala B').last);
      await tester.pumpAndSettle();

      // Digita um tempo que ainda não foi lançado.
      await tester.enterText(
        find.byKey(const Key('partner-time-minutes')),
        '38',
      );
      await tester.enterText(
        find.byKey(const Key('partner-time-seconds')),
        '12',
      );
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('partner-time-escaped')));
      await tester.tap(find.byKey(const Key('partner-time-escaped')));
      await tester.pump();
      expect(
        tester
            .widget<SwitchListTile>(
              find.byKey(const Key('partner-time-escaped')),
            )
            .value,
        isFalse,
      );
      final readsBefore = gateway.reads;

      // Puxa a tela para baixo. O painel relido vem sem a Sala B.
      await tester.drag(find.byType(ListView).first, const Offset(0, 700));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      // O gesto releu os tempos e o painel.
      expect(gateway.reads, greaterThan(readsBefore));
      final container = ProviderScope.containerOf(
        tester.element(find.byType(PartnerRankingSection)),
      );
      expect(
        container.read(partnerDeskProvider).value?.rooms.map((room) => room.id),
        ['sala-a'],
      );
      expect(tester.takeException(), isNull);

      // A sala escolhida continua a Sala B.
      final dropdown = tester.state<FormFieldState<String>>(
        find.byKey(const Key('partner-ranking-room')),
      );
      expect(dropdown.value, 'sala-b');

      // O tempo digitado e ainda não lançado continua no formulário.
      final minutes = tester.widget<TextField>(
        find.byKey(const Key('partner-time-minutes')),
      );
      final seconds = tester.widget<TextField>(
        find.byKey(const Key('partner-time-seconds')),
      );
      expect(minutes.controller?.text, '38');
      expect(seconds.controller?.text, '12');
      final escaped = tester.widget<SwitchListTile>(
        find.byKey(const Key('partner-time-escaped')),
      );
      expect(escaped.value, isFalse);
    },
  );
}
