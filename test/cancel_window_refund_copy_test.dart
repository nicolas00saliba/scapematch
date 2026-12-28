import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';
import 'package:scapematch/features/legal/legal_documents.dart';

void main() {
  test('prazo da sala fala do valor pago menos a taxa, sem pagamento simulado', () {
    for (final hours in [2, 6]) {
      final label = GroupMessages.cancelWindowLabel(hours);
      expect(label, contains('$hours horas'));
      expect(label, contains('valor pago menos a taxa de pagamento'));
      expect(label, contains('não há reembolso'));
      expect(label, isNot(contains('simulado')));
      expect(label, isNot(contains('devolve o pagamento.')));
      expect(
        GroupMessages.paymentPolicy(closed: true, hours: hours),
        label,
      );
    }
    expect(
      GroupMessages.cancelWindowLabel(1),
      contains('1 hora ou mais'),
    );
  });

  test('política de reembolso não promete o valor capturado inteiro', () {
    expect(
      LegalDocuments.refundBody,
      contains('devolve o valor pago menos a taxa de pagamento'),
    );
    expect(
      LegalDocuments.refundBody,
      isNot(contains('devolve o que já tiver sido capturado')),
    );
  });
}
