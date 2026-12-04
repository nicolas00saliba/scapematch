import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/auth/data/password_recovery.dart';
import 'package:scapematch/features/auth/data/password_strength.dart';
import 'package:scapematch/features/auth/presentation/password_recovery_gate.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_account.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

import 'support/pump_parceiro.dart';

void main() {
  tearDown(clearPasswordRecovery);

  testWidgets('o Parceiro pede o e-mail sem dizer se a conta existe', (
    tester,
  ) async {
    await pumpParceiro(tester, size: const Size(400, 1800));
    await tester.enterText(
      find.byKey(PartnerKeys.partnerEmail),
      'casa@exemplo.com',
    );
    await tester.ensureVisible(find.byKey(PartnerKeys.partnerForgotPassword));
    await tester.tap(find.byKey(PartnerKeys.partnerForgotPassword));
    await tester.pumpAndSettle();

    expect(find.text('Nova senha'), findsOneWidget);
    expect(find.text(resetAskBody), findsOneWidget);
    final email = tester.widget<TextField>(find.byKey(AppKeys.resetEmail));
    expect(email.controller?.text, 'casa@exemplo.com');

    await tester.tap(find.byKey(AppKeys.resetSubmit));
    await tester.pumpAndSettle();
    expect(find.text(resetSentExample), findsOneWidget);
    expect(find.textContaining('não existe'), findsNothing);
    expect(find.textContaining('não encontramos'), findsNothing);
  });

  testWidgets('a recuperação pede senha nova, recusa a fraca e segue logado', (
    tester,
  ) async {
    var saves = 0;
    await pumpParceiro(
      tester,
      size: const Size(400, 1800),
      overrides: [
        recoverPasswordProvider.overrideWithValue((password) async {
          saves += 1;
          return null;
        }),
      ],
    );
    await tester.enterText(find.byKey(PartnerKeys.partnerEmail), 'a');
    await tester.enterText(find.byKey(PartnerKeys.partnerPassword), 'b');
    await tester.tap(find.byKey(PartnerKeys.partnerSubmit));
    await tester.pumpAndSettle();
    expect(find.text(partnerDemoAccount.houseName), findsOneWidget);

    presentPasswordRecovery(PasswordRecoveryPhase.choosePassword);
    await tester.pumpAndSettle();
    expect(find.text(recoveryChooseTitle), findsOneWidget);
    expect(find.byKey(AppKeys.recoveryRule), findsOneWidget);
    expect(find.text(passwordRuleMessage), findsWidgets);
    expect(saves, 0);

    await tester.enterText(find.byKey(AppKeys.recoveryPassword), 'curta1');
    await tester.enterText(
      find.byKey(AppKeys.recoveryPasswordConfirm),
      'curta1',
    );
    await tester.tap(find.byKey(AppKeys.recoverySubmit));
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.recoveryError), findsOneWidget);
    expect(find.text(recoveryChooseTitle), findsOneWidget);
    expect(find.text(partnerDemoAccount.houseName), findsOneWidget);
    expect(saves, 0);

    await tester.enterText(find.byKey(AppKeys.recoveryPassword), 'sala1234');
    await tester.enterText(
      find.byKey(AppKeys.recoveryPasswordConfirm),
      'sala1234',
    );
    await tester.ensureVisible(find.byKey(AppKeys.recoverySubmit));
    await tester.tap(find.byKey(AppKeys.recoverySubmit));
    await tester.pumpAndSettle();
    expect(find.text(passwordRecoverySavedMessage), findsOneWidget);
    expect(saves, 1);

    await tester.tap(find.byKey(AppKeys.recoveryContinue));
    await tester.pumpAndSettle();
    expect(find.text(recoveryChooseTitle), findsNothing);
    expect(find.text(partnerDemoAccount.houseName), findsOneWidget);
    expect(find.text('Entrar'), findsNothing);
  });
}
