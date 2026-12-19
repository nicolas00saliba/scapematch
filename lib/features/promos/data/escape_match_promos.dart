import 'package:dominio/dominio.dart';
import 'package:scapematch/core/formatting/money_format.dart';
import 'package:scapematch/features/scape_points/domain/scape_wallet.dart';

/// Oferta da própria EscapeMatch. Os números saem de [PublicRewardRules],
/// a mesma leitura que o cadastro e a carteira de pontos usam.
class EscapeMatchPromo {
  const EscapeMatchPromo({
    required this.id,
    required this.title,
    required this.kicker,
    required this.detail,
    required this.action,
    required this.route,
  });

  final String id;

  /// Rótulo do cartão. Os testes do carrossel acham o quadro por este texto.
  final String title;
  final String kicker;
  final String detail;
  final String action;

  /// Rota do app. Visitante vai ao cadastro no desconto da primeira sessão;
  /// conta ativa vai às salas. Pontos e indicação abrem a mesma carteira.
  final String route;
}

/// Passaporte já na Home: sala jogada indica que a primeira reserva saiu.
bool firstBookingUsedFromPassport({
  required bool signedIn,
  required bool livePassport,
  required int? distinctRooms,
  required bool passportEnabled,
}) {
  if (!signedIn || !livePassport) return false;
  if (!passportEnabled) return false;
  return (distinctRooms ?? 0) > 0;
}

/// Três ofertas que o checkout aplica hoje. Sem prazo, sem cupom e sem
/// os pontos de boas-vindas.
///
/// [signedIn] troca o CTA da primeira sessão. [firstBookingUsed] tira
/// esse cartão: a oferta já foi usada.
List<EscapeMatchPromo> escapeMatchPromos(
  PublicRewardRules rules, {
  bool signedIn = false,
  bool firstBookingUsed = false,
}) {
  final organic = formatBasisPoints(rules.organicFirstBookingDiscountBps);
  final withCode = formatBasisPoints(rules.firstBookingDiscountBps);
  final from = formatBasisPoints(rules.c2cFromBps);
  final mid = formatBasisPoints(rules.c2cMidBps);
  final high = formatBasisPoints(rules.c2cHighBps);
  final hundred = formatPrice(rules.pointValueCents * 100);
  return [
    if (!firstBookingUsed)
      EscapeMatchPromo(
        id: 'primeira',
        title: '$organic na primeira reserva',
        kicker: 'Primeira sessão',
        detail:
            'Sem código, $organic. Com código, $withCode no lugar dos $organic. Não soma.',
        action: signedIn ? 'Ver salas' : 'Criar conta',
        route: signedIn ? '/rooms/popular' : '/cadastro',
      ),
    EscapeMatchPromo(
      id: 'pontos',
      title: '100 pontos = $hundred',
      kicker: 'Scape Points',
      detail:
          'Os pontos se acumulam para dar desconto e para jogar de graça. '
          'Dá para pagar a sala em dinheiro, em pontos ou nos dois. '
          'A sala grátis é o preço da sala mais barata, em pontos.',
      action: 'Ver pontos',
      route: '/account/referral',
    ),
    EscapeMatchPromo(
      id: 'indique',
      title: 'Indique amigos',
      kicker: 'Até $high em pontos',
      detail:
          '$from desde o primeiro indicado ativo, $mid a partir de '
          '${rules.c2cMidActive} e $high a partir de ${rules.c2cHighActive}.',
      action: 'Indicar',
      route: '/account/referral',
    ),
  ];
}
