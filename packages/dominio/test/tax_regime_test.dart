import 'package:dominio/dominio.dart';
import 'package:test/test.dart';

void main() {
  test('o fio do regime vai e volta, e texto desconhecido vira não informado', () {
    for (final regime in TaxRegime.values) {
      expect(taxRegimeFromWire(taxRegimeWire(regime)), regime);
    }
    expect(taxRegimeFromWire(''), TaxRegime.naoInformado);
    expect(taxRegimeFromWire('lucro'), TaxRegime.naoInformado);
    expect(taxRegimeLabel(TaxRegime.simplesHibrido), 'Simples com ISS por fora');
    expect(taxRegimeLabel(TaxRegime.naoInformado), 'Não informado');
  });

  test('alerta junta regime CPF, não informado, ou casa sem CNPJ e sem dados', () {
    expect(
      fiscalAttentionReasons(
        regime: TaxRegime.cpf,
        hasCnpj: false,
        hasFiscalData: false,
      ),
      ['regime_cpf', 'sem_cnpj_sem_dados_fiscais'],
    );
    expect(
      fiscalAttentionReasons(
        regime: TaxRegime.naoInformado,
        hasCnpj: true,
        hasFiscalData: true,
      ),
      ['regime_nao_informado'],
    );
    expect(
      fiscalAttentionReasons(
        regime: TaxRegime.lucroReal,
        hasCnpj: false,
        hasFiscalData: false,
      ),
      ['sem_cnpj_sem_dados_fiscais'],
    );
    expect(
      needsFiscalAttention(
        regime: TaxRegime.mei,
        hasCnpj: true,
        hasFiscalData: false,
      ),
      isFalse,
    );
    expect(
      needsFiscalAttention(
        regime: TaxRegime.simplesPuro,
        hasCnpj: true,
        hasFiscalData: true,
      ),
      isFalse,
    );
    expect(fiscalAttentionLabel('regime_cpf'), 'Regime CPF');
    expect(
      fiscalAttentionLabel('sem_cnpj_sem_dados_fiscais'),
      'Sem CNPJ e sem dados fiscais',
    );
  });

  test('NFS-e de serviço registrada é só autorizada ou simulada', () {
    expect(serviceInvoiceIsRegistered('authorized'), isTrue);
    expect(serviceInvoiceIsRegistered('simulated'), isTrue);
    for (final status in [
      'scheduled',
      'processing',
      'error',
      'canceled',
      'sem_emissao',
      '',
    ]) {
      expect(serviceInvoiceIsRegistered(status), isFalse, reason: status);
    }
    expect(serviceInvoiceIsRegistered(null), isFalse);
    expect(registeredServiceInvoiceStatuses, {'authorized', 'simulated'});
  });

  test('25% de comissão deixa 75% com a casa, e o livro ganha da fórmula', () {
    expect(houseSplitPercent(defaultPlatformCommissionBps), 75);
    expect(defaultHouseTransferCents(10000), 7500);
    expect(
      reportedCommissionCents(
        totalCents: 10000,
        commissionBps: defaultPlatformCommissionBps,
      ),
      2500,
    );
    expect(
      reportedCommissionCents(
        ledgerNetCents: 1800,
        totalCents: 10000,
        commissionBps: defaultPlatformCommissionBps,
      ),
      1800,
    );
    expect(
      reportedTransferCents(
        ledgerNetCents: 8200,
        totalCents: 10000,
        commissionCents: 1800,
      ),
      8200,
    );
    expect(
      reportedCommissionCents(
        ledgerNetCents: 0,
        totalCents: 4000,
        commissionBps: 2500,
      ),
      0,
    );
  });

  test('o CSV do informe usa ponto e vírgula e avisa que o leiaute não saiu', () {
    final csv = intermediationCsv([
      IntermediationOperation(
        venueName: 'Casa "Ninja"; Centro',
        documentKind: 'cnpj',
        documentNumber: '12345678000190',
        paidAt: DateTime(2026, 12, 3),
        totalCents: 16000,
        billingType: 'PIX',
        commissionCents: 4000,
        transferredCents: 12000,
      ),
      IntermediationOperation(
        venueName: 'Sala do João',
        documentKind: 'cpf',
        documentNumber: '39053344705',
        paidAt: DateTime(2026, 12, 10),
        totalCents: 8000,
        billingType: 'CREDIT_CARD',
        commissionCents: 2000,
        transferredCents: 6000,
      ),
    ]);
    expect(csv, startsWith('\uFEFF'));
    expect(csv.contains(intermediationLayoutNotice), isFalse);
    expect(
      csv,
      contains(
        'Casa;CNPJ ou CPF;Data;Valor total;Forma de pagamento;'
        'Comissão da EscapeMatch;Valor repassado',
      ),
    );
    expect(
      csv,
      contains(
        '"Casa ""Ninja""; Centro";"12.345.678/0001-90";"03/12/2026";'
        '"160,00";"Pix";"40,00";"120,00"',
      ),
    );
    expect(
      csv,
      contains(
        '"Sala do João";"390.533.447-05";"10/12/2026";"80,00";"Cartão";"20,00";"60,00"',
      ),
    );
    expect(intermediationCsvFilename(2026, 12), 'informe-intermediacao-2026-12.csv');
    expect(
      intermediationLayoutNotice,
      contains('art. 22, § 5º, da LC 214/2025'),
    );
    expect(intermediationLayoutNotice, contains('ainda não foi publicado'));
  });

  test('documento incompleto não finge máscara', () {
    expect(formatTaxDocument('cnpj', ''), 'CNPJ não informado');
    expect(formatTaxDocument('cpf', '123'), 'CPF 123');
    expect(paymentMethodLabel('PIX'), 'Pix');
    expect(paymentMethodLabel('CREDIT_CARD'), 'Cartão');
    expect(paymentMethodLabel('BOLETO'), 'BOLETO');
  });
}