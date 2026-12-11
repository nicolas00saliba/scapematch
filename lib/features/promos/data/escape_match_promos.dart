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

  /// Rota do app. Cadastro para o desconto da primeira sessão;
  /// pontos e indicação abrem a mesma carteira.
  final String route;
}

/// Três ofertas que o checkout aplica hoje. Sem prazo, sem cupom e sem
/// os pontos de boas-vindas.
List<EscapeMatchPromo> escapeMatchPromos(PublicRewardRules rules) {
  final organic = formatBasisPoints(rules.organicFirstBookingDiscountBps);
  final withCode = formatBasisPoints(rules.firstBookingDiscountBps);
  final from = formatBasisPoints(rules.c2cFromBps);
  final mid = formatBasisPoints(rules.c2cMidBps);
  final high = formatBasisPoints(rules.c2cHighBps);
  final hundred = formatPrice(rules.pointValueCents * 100);
  return [
    EscapeMatchPromo(
      id: 'primeira',
      title: '$organic na primeira reserva',
      kicker: 'Primeira sessão',
      detail: 'Crie a conta e ganhe $organic. Com código, $withCode.',
      action: 'Criar conta',
      route: '/cadastro',
    ),
    EscapeMatchPromo(
      id: 'pontos',
      title: '100 pontos = $hundred',
      kicker: 'Escape Points',
      detail: 'Use para pagar sua vaga.',
      action: 'Ver pontos',
      route: '/account/referral',
    ),
    EscapeMatchPromo(
      id: 'indique',
      title: 'Indique amigos',
      kicker: 'Até $high em pontos',
      detail:
          '$from no 1º ativo, $mid com ${rules.c2cMidActive} e '
          '$high com ${rules.c2cHighActive}.',
      action: 'Indicar',
      route: '/account/referral',
    ),
  ];
}
