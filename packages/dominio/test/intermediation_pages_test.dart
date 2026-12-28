import 'package:dominio/dominio.dart';
import 'package:test/test.dart';

void main() {
  test('a exportação pede páginas até cobrir o mês', () async {
    final calls = <int>[];
    final rows = await allIntermediationRows(
      pageSize: 2,
      load: (offset, limit) async {
        calls.add(offset);
        expect(limit, 2);
        const total = 5;
        final page = [
          for (var i = offset; i < offset + limit && i < total; i++) _row(i),
        ];
        return IntermediationSlice(count: total, rows: page);
      },
    );

    expect(calls, [0, 2, 4]);
    expect(rows, hasLength(5));
    expect(rows.map((row) => row.venueName), [
      'Casa 0',
      'Casa 1',
      'Casa 2',
      'Casa 3',
      'Casa 4',
    ]);
  });

  test('página cheia que já é o mês inteiro não pede outra', () async {
    var calls = 0;
    final rows = await allIntermediationRows(
      pageSize: 2,
      load: (offset, limit) async {
        calls++;
        expect(offset, 0);
        return IntermediationSlice(count: 2, rows: [_row(0), _row(1)]);
      },
    );

    expect(calls, 1);
    expect(rows, hasLength(2));
  });

  test('mês vazio para na primeira página', () async {
    var calls = 0;
    final rows = await allIntermediationRows(
      load: (offset, limit) async {
        calls++;
        expect(limit, intermediationReportPageSize);
        return const IntermediationSlice(count: 0, rows: []);
      },
    );

    expect(calls, 1);
    expect(rows, isEmpty);
  });
}

IntermediationOperation _row(int index) {
  return IntermediationOperation(
    venueName: 'Casa $index',
    documentKind: 'cnpj',
    documentNumber: '12345678000190',
    paidAt: DateTime(2026, 12, 1),
    totalCents: 1000,
    billingType: 'PIX',
    commissionCents: 250,
    transferredCents: 750,
  );
}
