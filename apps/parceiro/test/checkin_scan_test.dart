import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch_parceiro/features/partner/data/partner_repository.dart';
import 'package:scapematch_parceiro/features/partner/presentation/checkin_scan_sheet.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

void main() {
  testWidgets('validar o código mostra sucesso, repetido e outra casa', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: CheckinScanSheet(
              houseId: 'casa',
              onRedeem: (code) async {
                return switch (code) {
                  'AB23CD45' => const CheckinRedeemResult(
                    CheckinRedeemStatus.checkedIn,
                    playerName: 'Ana',
                  ),
                  'JAFEITO1' => const CheckinRedeemResult(
                    CheckinRedeemStatus.already,
                    playerName: 'Ana',
                  ),
                  'OUTRACAS' => const CheckinRedeemResult(
                    CheckinRedeemStatus.wrongHouse,
                  ),
                  _ => const CheckinRedeemResult(CheckinRedeemStatus.refunded),
                };
              },
            ),
          ),
        ),
      ),
    );

    expect(find.byKey(const Key('checkin-camera-fallback')), findsOneWidget);
    expect(
      find.text('Este navegador não lê QR pela câmera. Digite o código curto.'),
      findsOneWidget,
    );
    expect(find.textContaining('Chrome'), findsNothing);

    await _submit(tester, 'AB23CD45');
    expect(find.text('Check-in feito. Ana está na sessão.'), findsOneWidget);

    await _submit(tester, 'JAFEITO1');
    expect(find.text('Check-in já feito para Ana.'), findsOneWidget);

    await _submit(tester, 'OUTRACAS');
    expect(find.text('Este código é de outra casa.'), findsOneWidget);

    await _submit(tester, 'ESTORNO1');
    expect(
      find.text('Reserva estornada. O check-in não entra.'),
      findsOneWidget,
    );
  });
}

Future<void> _submit(WidgetTester tester, String code) async {
  await tester.enterText(find.byKey(PartnerKeys.checkinCode), code);
  await tester.tap(find.byKey(PartnerKeys.checkinSubmit));
  await tester.pump();
}
