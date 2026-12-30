/// Dígitos verificadores de CPF e CNPJ, no mesmo critério do banco.
bool documentCheckDigitsOk(String kind, String raw) {
  final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (kind == 'cpf') return _cpfOk(digits);
  if (kind == 'cnpj') return _cnpjOk(digits);
  return false;
}

bool _cpfOk(String digits) {
  if (digits.length != 11 || RegExp(r'^(\d)\1{10}$').hasMatch(digits)) {
    return false;
  }
  var sum = 0;
  for (var i = 0; i < 9; i++) {
    sum += int.parse(digits[i]) * (10 - i);
  }
  var digit = (sum * 10) % 11;
  if (digit == 10) digit = 0;
  if (digit != int.parse(digits[9])) return false;
  sum = 0;
  for (var i = 0; i < 10; i++) {
    sum += int.parse(digits[i]) * (11 - i);
  }
  digit = (sum * 10) % 11;
  if (digit == 10) digit = 0;
  return digit == int.parse(digits[10]);
}

bool _cnpjOk(String digits) {
  if (digits.length != 14 || RegExp(r'^(\d)\1{13}$').hasMatch(digits)) {
    return false;
  }
  int check(String base, List<int> weights) {
    var sum = 0;
    for (var i = 0; i < weights.length; i++) {
      sum += int.parse(base[i]) * weights[i];
    }
    final rest = sum % 11;
    return rest < 2 ? 0 : 11 - rest;
  }

  final first = check(digits, const [5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2]);
  if (first != int.parse(digits[12])) return false;
  final second = check(digits, const [6, 5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2]);
  return second == int.parse(digits[13]);
}
