import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/retry.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/formatting/money_format.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch_parceiro/features/partner/data/supabase_partner_repository.dart';
import 'package:scapematch_parceiro/features/partner/data/venue_withdrawal_repository.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_snapshot.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_home_screen.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

void main() {
  test('o cálculo só aceita centavo inteiro', () {
    expect(
      reservationCustodyOf([
        {
          'sold_cents': 32250,
          'to_release_cents': '9000',
          'released_cents': 8000,
        },
      ]),
      (toReleaseCents: 9000, releasedCents: 8000),
    );
    expect(
      reservationCustodyOf({
        'to_release_cents': 0,
        'released_cents': -1,
      }),
      (toReleaseCents: 0, releasedCents: -1),
    );
    expect(reservationCustodyOf([]), isNull);
    expect(reservationCustodyOf(null), isNull);
    expect(
      reservationCustodyOf({
        'to_release_cents': 10.5,
        'released_cents': 0,
      }),
      isNull,
    );
    expect(strictCents('12.5'), isNull);
    expect(strictCents(' 8000 '), 8000);
  });

  testWidgets('a casa vê vendido, a liberar e já liberado', (tester) async {
    await _pump(tester, toReleaseCents: 9000, releasedCents: 8000);

    expect(find.text(PartnerMessages.balanceTitle), findsOneWidget);
    expect(find.text(PartnerMessages.balanceIntro), findsOneWidget);
    expect(find.text(PartnerMessages.soldLabel), findsOneWidget);
    expect(find.text(formatPrice(20000)), findsWidgets);
    expect(find.byKey(PartnerKeys.partnerToRelease), findsOneWidget);
    expect(find.text(PartnerMessages.toReleaseLabel), findsOneWidget);
    expect(find.text(formatPrice(9000)), findsOneWidget);
    expect(find.byKey(PartnerKeys.partnerReleased), findsOneWidget);
    expect(find.text(PartnerMessages.releasedLabel), findsOneWidget);
    expect(find.text(formatPrice(8000)), findsOneWidget);
    expect(find.text('Saldo do PagBank ainda indisponível'), findsNothing);
    expect(find.text('Estimativa. Não é o saldo da conta PagBank.'), findsNothing);
    expect(find.byKey(PartnerKeys.reservationsLedger), findsOneWidget);
  });

  testWidgets('sem o cálculo a tela não inventa a custódia', (tester) async {
    await _pump(tester);

    expect(find.text(PartnerMessages.soldLabel), findsOneWidget);
    expect(find.text(formatPrice(20000)), findsWidgets);
    expect(find.text(PartnerMessages.toReleaseLabel), findsNothing);
    expect(find.text(PartnerMessages.releasedLabel), findsNothing);
    expect(find.text('Saldo do PagBank ainda indisponível'), findsNothing);
    expect(find.byKey(PartnerKeys.partnerNet), findsOneWidget);
  });
}

Future<void> _pump(
  WidgetTester tester, {
  int? toReleaseCents,
  int? releasedCents,
}) async {
  tester.view.physicalSize = const Size(412, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      retry: noAutomaticRetry,
      overrides: [
        venueWithdrawalRepositoryProvider.overrideWithValue(
          MemoryVenueWithdrawalRepository(VenuePayoutSnapshot.sample()),
        ),
      ],
      child: MaterialApp(
        theme: buildAppTheme(Brightness.light),
        locale: const Locale('pt', 'BR'),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: PartnerHome(
          snapshot: _snapshot(
            toReleaseCents: toReleaseCents,
            releasedCents: releasedCents,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

PartnerSnapshot _snapshot({int? toReleaseCents, int? releasedCents}) {
  return PartnerSnapshot(
    house: const EscapeHouse(
      id: 'casa-1',
      cityId: 'curitiba',
      name: 'Casa do Saldo',
      neighborhood: 'Centro',
      latitude: -25.4,
      longitude: -49.2,
      receivesPayments: true,
    ),
    now: DateTime(2026, 11, 12, 12),
    grossCents: 20000,
    commissionCents: 2000,
    netCents: 18000,
    reservedCents: 4000,
    toReleaseCents: toReleaseCents,
    releasedCents: releasedCents,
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
