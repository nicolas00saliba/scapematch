import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch_parceiro/features/partner/presentation/session_recap_form.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

void main() {
  testWidgets('a casa lança 45m 22s e Escapou', (tester) async {
    int? savedSeconds;
    bool? savedEscaped;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SessionRecapForm(
            durationMinutes: 60,
            onPickPhoto: () async => Uint8List.fromList(const [1]),
            onSave: ({required elapsedSeconds, required escaped, photo}) async {
              savedSeconds = elapsedSeconds;
              savedEscaped = escaped;
              expect(photo, isNotNull);
              return null;
            },
          ),
        ),
      ),
    );

    await tester.enterText(find.byKey(PartnerKeys.recapMinutes), '45');
    await tester.enterText(find.byKey(PartnerKeys.recapSeconds), '22');
    await tester.tap(find.byKey(PartnerKeys.recapEscaped));
    await tester.pump();
    await tester.tap(find.byKey(PartnerKeys.recapPhoto));
    await tester.pump();
    await tester.tap(find.byKey(PartnerKeys.recapSave));
    await tester.pump();

    expect(savedSeconds, (45 * 60) + 22);
    expect(savedEscaped, isTrue);
    expect(find.text('Resultado na reserva dos jogadores.'), findsOneWidget);
  });

  testWidgets('segundos acima de 59 e tempo vazio não gravam', (tester) async {
    var saved = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SessionRecapForm(
            durationMinutes: 60,
            onPickPhoto: () async => null,
            onSave: ({required elapsedSeconds, required escaped, photo}) async {
              saved = true;
              return null;
            },
          ),
        ),
      ),
    );

    await tester.enterText(find.byKey(PartnerKeys.recapMinutes), '45');
    await tester.enterText(find.byKey(PartnerKeys.recapSeconds), '70');
    await tester.tap(find.byKey(PartnerKeys.recapEscaped));
    await tester.pump();
    await tester.tap(find.byKey(PartnerKeys.recapSave));
    await tester.pump();
    expect(find.text('Os segundos ficam entre 0 e 59.'), findsOneWidget);
    expect(saved, isFalse);

    await tester.enterText(find.byKey(PartnerKeys.recapSeconds), '0');
    await tester.enterText(find.byKey(PartnerKeys.recapMinutes), '0');
    await tester.tap(find.byKey(PartnerKeys.recapSave));
    await tester.pump();
    expect(
      find.text('O tempo fica entre 1 segundo e a duração da sala.'),
      findsOneWidget,
    );
    expect(saved, isFalse);
  });
}
