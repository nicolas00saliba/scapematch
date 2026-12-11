import 'package:intl/intl.dart';

/// Formats a fictional price stored in cents, for example 10900 → "R$ 109,00".
String formatPrice(int priceCents) {
  final format = NumberFormat.currency(
    locale: 'pt_BR',
    symbol: 'R\$',
    decimalDigits: 2,
  );
  return format.format(priceCents / 100);
}

/// Preço por pessoa vindo do cadastro da sala.
///
/// Valor inteiro sai sem centavos (`R$ 100 / pessoa`). [tight] cola a barra
/// no detalhe da sala (`R$ 100/pessoa`).
String formatPricePerPerson(int priceCents, {bool tight = false}) {
  final whole = priceCents % 100 == 0;
  final amount = whole
      ? 'R\$ ${NumberFormat.decimalPattern('pt_BR').format(priceCents ~/ 100)}'
      : formatPrice(priceCents);
  return tight ? '$amount/pessoa' : '$amount / pessoa';
}
