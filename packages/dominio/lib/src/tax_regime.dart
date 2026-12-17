import 'package:dominio/src/commission.dart';

/// Regime fiscal da casa. O valor gravado é o nome do enum no banco.
enum TaxRegime {
  cpf,
  mei,
  simplesPuro,
  simplesHibrido,
  lucroPresumido,
  lucroReal,
  naoInformado,
}

/// Comissão de plataforma quando a cobrança não traz outra taxa.
///
/// 2500 basis points são 25%. A casa fica com 75%, o corte de
/// `houseSplitPercent` em `pagbank_split.dart`. A migration
/// `20261111163545_commission_default_25` gravou o mesmo padrão.
const defaultPlatformCommissionBps = 2500;

/// NFS-e de serviço que já conta como registrada.
///
/// Autorizada, ou simulada no sandbox. Agendada, em processamento, com erro,
/// cancelada ou sem emissão não entram. A função
/// `admin_fiscal_attention` usa esta mesma lista.
const registeredServiceInvoiceStatuses = {'authorized', 'simulated'};

/// O leiaute oficial ainda não saiu. A frase fica na tela do informe.
const intermediationLayoutNotice =
    'O leiaute oficial do art. 22, § 5º, da LC 214/2025 ainda não foi '
    'publicado. Este arquivo junta os dados da obrigação de informar. '
    'Não é o arquivo que a Receita vai pedir.';

const defaultVenueTaxRegistration = VenueTaxRegistration(
  regime: TaxRegime.naoInformado,
  emitsFullOperationInvoice: false,
);

/// O que a casa declara sobre o próprio enquadramento.
class VenueTaxRegistration {
  const VenueTaxRegistration({
    required this.regime,
    required this.emitsFullOperationInvoice,
  });

  final TaxRegime regime;

  /// A casa emite a NFS-e do serviço pelo valor total da operação.
  ///
  /// É uma declaração. Não liga nem desliga a emissão.
  final bool emitsFullOperationInvoice;

  VenueTaxRegistration copyWith({
    TaxRegime? regime,
    bool? emitsFullOperationInvoice,
  }) {
    return VenueTaxRegistration(
      regime: regime ?? this.regime,
      emitsFullOperationInvoice:
          emitsFullOperationInvoice ?? this.emitsFullOperationInvoice,
    );
  }
}

/// Uma operação intermediada, pronta para o informe mensal.
class IntermediationOperation {
  const IntermediationOperation({
    required this.venueName,
    required this.documentKind,
    required this.documentNumber,
    required this.paidAt,
    required this.totalCents,
    required this.billingType,
    required this.commissionCents,
    required this.transferredCents,
    this.commissionSource = 'snapshot',
  });

  final String venueName;

  /// `cpf` ou `cnpj`.
  final String documentKind;
  final String documentNumber;
  final DateTime paidAt;
  final int totalCents;

  /// `PIX` ou `CREDIT_CARD`, como a cobrança gravou.
  final String billingType;
  final int commissionCents;
  final int transferredCents;

  /// `ledger` quando o livro tem a comissão. `snapshot` quando a conta
  /// usou a taxa fotografada na cobrança.
  final String commissionSource;
}

String taxRegimeWire(TaxRegime regime) {
  return switch (regime) {
    TaxRegime.cpf => 'cpf',
    TaxRegime.mei => 'mei',
    TaxRegime.simplesPuro => 'simples_puro',
    TaxRegime.simplesHibrido => 'simples_hibrido',
    TaxRegime.lucroPresumido => 'lucro_presumido',
    TaxRegime.lucroReal => 'lucro_real',
    TaxRegime.naoInformado => 'nao_informado',
  };
}

TaxRegime taxRegimeFromWire(String raw) {
  final wire = raw.trim();
  for (final regime in TaxRegime.values) {
    if (taxRegimeWire(regime) == wire) return regime;
  }
  return TaxRegime.naoInformado;
}

String taxRegimeLabel(TaxRegime regime) {
  return switch (regime) {
    TaxRegime.cpf => 'CPF',
    TaxRegime.mei => 'MEI',
    TaxRegime.simplesPuro => 'Simples Nacional',
    TaxRegime.simplesHibrido => 'Simples com ISS por fora',
    TaxRegime.lucroPresumido => 'Lucro presumido',
    TaxRegime.lucroReal => 'Lucro real',
    TaxRegime.naoInformado => 'Não informado',
  };
}

String taxRegimeHint(TaxRegime regime) {
  return switch (regime) {
    TaxRegime.cpf => 'Pessoa física. A nota do jogo não sai por este cadastro.',
    TaxRegime.mei => 'Microempreendedor individual.',
    TaxRegime.simplesPuro => 'Simples Nacional, com o ISS dentro do DAS.',
    TaxRegime.simplesHibrido => 'Simples Nacional, com ISS cobrado à parte.',
    TaxRegime.lucroPresumido => 'Lucro presumido.',
    TaxRegime.lucroReal => 'Lucro real.',
    TaxRegime.naoInformado => 'A casa ainda não escolheu.',
  };
}

/// Códigos do alerta, na ordem em que a tela e o SQL os listam.
List<String> fiscalAttentionReasons({
  required TaxRegime regime,
  required bool hasCnpj,
  required bool hasFiscalData,
}) {
  final reasons = <String>[];
  if (regime == TaxRegime.cpf) reasons.add('regime_cpf');
  if (regime == TaxRegime.naoInformado) reasons.add('regime_nao_informado');
  if (!hasCnpj && !hasFiscalData) {
    reasons.add('sem_cnpj_sem_dados_fiscais');
  }
  return reasons;
}

bool needsFiscalAttention({
  required TaxRegime regime,
  required bool hasCnpj,
  required bool hasFiscalData,
}) {
  return fiscalAttentionReasons(
    regime: regime,
    hasCnpj: hasCnpj,
    hasFiscalData: hasFiscalData,
  ).isNotEmpty;
}

String fiscalAttentionLabel(String code) {
  return switch (code) {
    'regime_cpf' => 'Regime CPF',
    'regime_nao_informado' => 'Regime não informado',
    'sem_cnpj_sem_dados_fiscais' => 'Sem CNPJ e sem dados fiscais',
    _ => code,
  };
}

bool serviceInvoiceIsRegistered(String? status) {
  return status != null && registeredServiceInvoiceStatuses.contains(status);
}

/// Comissão do informe. O livro ganha da fórmula.
///
/// Sem lançamento, vale [commissionCents] na taxa da cobrança. A padrão,
/// quando a cobrança também não trouxe taxa, é [defaultPlatformCommissionBps].
int reportedCommissionCents({
  int? ledgerNetCents,
  required int totalCents,
  required int commissionBps,
}) {
  final ledger = ledgerNetCents;
  if (ledger != null) return ledger;
  return commissionCents(totalCents, commissionBps);
}

/// Valor repassado. O livro da casa ganha da conta total menos comissão.
int reportedTransferCents({
  int? ledgerNetCents,
  required int totalCents,
  required int commissionCents,
}) {
  final ledger = ledgerNetCents;
  if (ledger != null) return ledger;
  return totalCents - commissionCents;
}

String paymentMethodLabel(String billingType) {
  return switch (billingType) {
    'PIX' => 'Pix',
    'CREDIT_CARD' => 'Cartão',
    _ => billingType,
  };
}

String formatTaxDocument(String kind, String digits) {
  final only = digits.replaceAll(RegExp(r'\D'), '');
  if (kind == 'cpf' && only.length == 11) {
    return '${only.substring(0, 3)}.${only.substring(3, 6)}.'
        '${only.substring(6, 9)}-${only.substring(9)}';
  }
  if (kind == 'cnpj' && only.length == 14) {
    return '${only.substring(0, 2)}.${only.substring(2, 5)}.'
        '${only.substring(5, 8)}/${only.substring(8, 12)}-${only.substring(12)}';
  }
  if (only.isEmpty) {
    return kind == 'cnpj' ? 'CNPJ não informado' : 'CPF não informado';
  }
  final label = kind == 'cnpj' ? 'CNPJ' : 'CPF';
  return '$label $only';
}

String csvMoney(int cents) {
  final negative = cents < 0;
  final abs = cents.abs();
  final whole = abs ~/ 100;
  final frac = (abs % 100).toString().padLeft(2, '0');
  return '${negative ? '-' : ''}$whole,$frac';
}

String csvDate(DateTime date) {
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  return '$day/$month/${date.year}';
}

/// CSV com ponto e vírgula, para o Excel em português.
///
/// A data usa o calendário de [IntermediationOperation.paidAt], já no fuso
/// em que o informe foi montado.
String intermediationCsv(List<IntermediationOperation> rows) {
  final lines = <String>[
    'Casa;CNPJ ou CPF;Data;Valor total;Forma de pagamento;'
        'Comissão da EscapeMatch;Valor repassado',
    for (final row in rows) _csvLine(row),
  ];
  return '\uFEFF${lines.join('\n')}\n';
}

String intermediationCsvFilename(int year, int month) {
  final mm = month.toString().padLeft(2, '0');
  return 'informe-intermediacao-$year-$mm.csv';
}

String _csvLine(IntermediationOperation row) {
  final document = formatTaxDocument(row.documentKind, row.documentNumber);
  final cells = [
    row.venueName,
    document,
    csvDate(row.paidAt),
    csvMoney(row.totalCents),
    paymentMethodLabel(row.billingType),
    csvMoney(row.commissionCents),
    csvMoney(row.transferredCents),
  ];
  return cells.map(_csvCell).join(';');
}

/// Tamanho de cada página do informe. A tela pede uma. O CSV pede até o fim.
const intermediationReportPageSize = 500;

/// Uma página do informe mensal. [count] é o mês inteiro, não só esta página.
class IntermediationSlice {
  const IntermediationSlice({required this.count, required this.rows});

  final int count;
  final List<IntermediationOperation> rows;
}

/// Junta as páginas do informe até a última.
///
/// Para quando a página vem curta ou quando o acumulado alcança [IntermediationSlice.count].
Future<List<IntermediationOperation>> allIntermediationRows({
  required Future<IntermediationSlice> Function(int offset, int limit) load,
  int pageSize = intermediationReportPageSize,
}) async {
  if (pageSize < 1) {
    throw ArgumentError('A página do informe precisa de ao menos uma linha.');
  }
  final all = <IntermediationOperation>[];
  var offset = 0;
  while (true) {
    final page = await load(offset, pageSize);
    all.addAll(page.rows);
    if (page.rows.length < pageSize || page.count <= all.length) {
      return all;
    }
    offset += page.rows.length;
  }
}

String _csvCell(String value) {
  final guarded = _guardCsvFormula(value);
  return '"${guarded.replaceAll('"', '""')}"';
}

/// Excel abre fórmula em célula que começa com =, +, - ou @.
/// Tab e CR no início também disparam, inclusive quando escondem um desses.
String _guardCsvFormula(String value) {
  if (value.isEmpty) return value;
  final first = value.codeUnitAt(0);
  const risky = {0x3D, 0x2B, 0x2D, 0x40, 0x09, 0x0D};
  if (risky.contains(first)) return "'$value";
  return value;
}

/// Confere que 25% deixa 75% com a casa, o mesmo corte de [houseSplitPercent].
int defaultHouseTransferCents(int totalCents) {
  final commission = reportedCommissionCents(
    totalCents: totalCents,
    commissionBps: defaultPlatformCommissionBps,
  );
  return reportedTransferCents(
    totalCents: totalCents,
    commissionCents: commission,
  );
}
