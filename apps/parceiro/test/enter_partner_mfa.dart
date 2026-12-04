import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

/// Preenche senha e código do autenticador no diálogo da troca de conta.
Future<void> enterPartnerMfa(WidgetTester tester) async {
  await tester.pumpAndSettle();
  expect(find.byKey(PartnerKeys.withdrawalTotp), findsOneWidget);
  await tester.enterText(
    find.byKey(PartnerKeys.withdrawalPassword),
    'senha-da-casa',
  );
  await tester.enterText(find.byKey(PartnerKeys.withdrawalTotp), '123456');
  await tester.tap(find.byKey(PartnerKeys.withdrawalConfirm));
  await tester.pumpAndSettle();
}
