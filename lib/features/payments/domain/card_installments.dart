/// Parcela mínima da PagBank, R$ 5,00. À vista não usa este piso.
/// https://developer.pagbank.com.br/reference/criar-transacao-com-repasse-de-taxa
const minCardInstallmentParcelCents = 500;

const maxCardInstallments = 3;

const interestFreeCardInstallments = 3;

/// Uma opção da grade. O teto é 3x sem juros.
class CardInstallmentOption {
  const CardInstallmentOption({
    required this.count,
    required this.totalCents,
    required this.installmentCents,
    required this.interestFree,
    required this.enabled,
    this.disabledReason,
  });

  final int count;
  final int totalCents;
  final int installmentCents;
  final bool interestFree;
  final bool enabled;
  final String? disabledReason;

  /// O total aparece em toda parcela, inclusive sem juros.
  /// "3x de R$ 30" sozinho parece mensalidade.
  bool get showsTotal => enabled && count > 1;
}

/// Texto curto da opção atual. À vista, ou "3x sem juros".
String installmentChoiceLabel(CardInstallmentOption option) {
  if (option.count <= 1) return 'À vista';
  final badge = option.interestFree ? 'sem juros' : 'com juros';
  return '${option.count}x $badge';
}

/// Parcela arredondada para cima, em centavos. O total cobrado é [totalCents].
int cardInstallmentCents(int totalCents, int count) {
  if (count <= 1) return totalCents;
  return (totalCents + count - 1) ~/ count;
}

/// 1x a 3x, sem juros. Parcela abaixo de R$ 5 fica desabilitada.
List<CardInstallmentOption> cardInstallmentOptions({
  required int principalCents,
  Map<int, int> interestCentsByCount = const {},
}) {
  return [
    for (var count = 1; count <= maxCardInstallments; count++)
      _option(
        count: count,
        principalCents: principalCents,
        interest: interestCentsByCount[count],
      ),
  ];
}

bool _parcelTooSmall(int totalCents, int count) =>
    count > 1 && totalCents < minCardInstallmentParcelCents * count;

CardInstallmentOption _option({
  required int count,
  required int principalCents,
  required int? interest,
}) {
  final interestFree = count <= interestFreeCardInstallments;
  if (interestFree) {
    final tooSmall = _parcelTooSmall(principalCents, count);
    return CardInstallmentOption(
      count: count,
      totalCents: principalCents,
      installmentCents: cardInstallmentCents(principalCents, count),
      interestFree: true,
      enabled: !tooSmall,
      disabledReason: tooSmall ? 'parcela mínima de R\$ 5' : null,
    );
  }
  if (interest == null || interest < 0) {
    return CardInstallmentOption(
      count: count,
      totalCents: principalCents,
      installmentCents: cardInstallmentCents(principalCents, count),
      interestFree: false,
      enabled: false,
      disabledReason: 'Cotação indisponível',
    );
  }
  final total = principalCents + interest;
  final tooSmall = _parcelTooSmall(total, count);
  return CardInstallmentOption(
    count: count,
    totalCents: total,
    installmentCents: cardInstallmentCents(total, count),
    interestFree: false,
    enabled: !tooSmall,
    disabledReason: tooSmall ? 'parcela mínima de R\$ 5' : null,
  );
}

/// Lê a resposta de `create-charge` com `action: quote_installments`.
List<CardInstallmentOption> cardInstallmentsFromQuote(
  Map<String, dynamic> body,
) {
  final plans = body['plans'];
  if (plans is! List) return const [];
  final options = <CardInstallmentOption>[];
  for (final item in plans) {
    if (item is! Map) continue;
    final count = item['installments'];
    final total = item['amount_cents'];
    if (count is! int ||
        total is! int ||
        count < 1 ||
        count > maxCardInstallments) {
      continue;
    }
    final interestFree = item['interest_free'] == true;
    options.add(
      CardInstallmentOption(
        count: count,
        totalCents: total,
        installmentCents: cardInstallmentCents(total, count),
        interestFree: interestFree,
        enabled: item['enabled'] == true,
        disabledReason: item['enabled'] == true
            ? null
            : item['disabled_reason']?.toString() ?? 'Cotação indisponível',
      ),
    );
  }
  return options;
}
