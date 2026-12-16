import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/features/payments/domain/card_installments.dart';

void main() {
  test('parcela sem juros mostra o total cobrado', () {
    final options = cardInstallmentOptions(principalCents: 20000);
    expect(options[0].showsTotal, isFalse);
    expect(options[2].count, 3);
    expect(options[2].interestFree, isTrue);
    expect(options[2].showsTotal, isTrue);
    expect(options[2].totalCents, 20000);
    expect(installmentChoiceLabel(options[2]), '3x sem juros');
  });
}
