import 'package:dominio/dominio.dart';
import 'package:test/test.dart';

void main() {
  test('célula que o Excel leria como fórmula ganha apóstrofo', () {
    final csv = intermediationCsv([
      _row('=Casa'),
      _row('+Casa'),
      _row('-Casa'),
      _row('@Casa'),
      _row('\t=Casa'),
      _row('\r@Casa'),
      _row('Casa "segura"'),
    ]);

    expect(csv, contains('"\'=Casa"'));
    expect(csv, contains('"\'+Casa"'));
    expect(csv, contains('"\'-Casa"'));
    expect(csv, contains('"\'@Casa"'));
    expect(csv, contains('"\'\t=Casa"'));
    expect(csv, contains('"\'\r@Casa"'));
    expect(csv, contains('"Casa ""segura"""'));
    expect(csv, isNot(contains('"=Casa"')));
  });

  test('valor negativo também não vira fórmula, e aspas continuam dobradas', () {
    final csv = intermediationCsv([
      _row('=Casa "Ninja"', commissionCents: -100, transferredCents: -250),
    ]);

    expect(csv, contains('"\'=Casa ""Ninja"""'));
    expect(csv, contains('"\'-1,00"'));
    expect(csv, contains('"\'-2,50"'));
  });
}

IntermediationOperation _row(
  String name, {
  int commissionCents = 100,
  int transferredCents = 300,
}) {
  return IntermediationOperation(
    venueName: name,
    documentKind: 'cnpj',
    documentNumber: '12345678000190',
    paidAt: DateTime(2026, 12, 3),
    totalCents: 400,
    billingType: 'PIX',
    commissionCents: commissionCents,
    transferredCents: transferredCents,
  );
}
