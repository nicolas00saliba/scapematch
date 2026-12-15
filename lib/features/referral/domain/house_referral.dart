/// Painel de quem indica uma casa. Não traz e-mail de outra pessoa.
class HouseReferralPanel {
  const HouseReferralPanel({
    required this.displayName,
    required this.code,
    required this.payoutKind,
    required this.commissionCents,
    required this.houses,
  });

  final String displayName;
  final String code;
  final String payoutKind;
  final int commissionCents;
  final List<HouseReferralHouse> houses;

  String get link => 'https://escapematch.com.br/indicar?codigo=$code';
}

class HouseReferralHouse {
  const HouseReferralHouse({required this.name, required this.status});

  final String name;
  final String status;
}

const referHouseTitle = 'Indicar uma casa';

const referHouseIntro =
    'Informe seu nome e seu e-mail. Enviaremos a confirmação. '
    'Depois disso, o seu código fica no painel.';

const referHouseLinkLabel =
    'Conhece esta casa? Indique e ganhe 5% das reservas dela.';

const referHouseRules =
    '5% da parte da EscapeMatch, por 12 meses, em pontos ou por Pix. '
    'Não dá para indicar a própria casa. Cada casa só pode ser indicada uma vez. '
    'A conta usa as reservas pagas. Cancelamento e estorno descontam a parte.';

const referPayoutPoints = 'Escape Points';

const referPayoutPix = 'Dinheiro';

const referPixInvalid = 'Informe uma chave Pix válida.';

/// E-mail, telefone, CPF, CNPJ ou chave aleatória.
bool pixKeyLooksValid(String raw) {
  final value = raw.trim();
  if (value.isEmpty || value.length > 77) return false;
  if (RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value)) return true;
  if (RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  ).hasMatch(value)) {
    return true;
  }
  final digits = value.replaceAll(RegExp(r'\D'), '');
  if (RegExp(r'^\d{11}$').hasMatch(digits) ||
      RegExp(r'^\d{14}$').hasMatch(digits)) {
    return value.length <= 18;
  }
  return RegExp(r'^\+\d{12,15}$').hasMatch(value);
}
