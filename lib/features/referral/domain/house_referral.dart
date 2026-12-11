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
    'A indicação acompanha as reservas pagas e concluídas da casa. '
    'Reservas canceladas ou reembolsadas não entram. '
    'Se houver estorno depois, a parte é descontada. '
    'Valores e prazos podem mudar.';

const referPayoutPoints = 'Escape Points';

const referPayoutPix = 'Dinheiro';
