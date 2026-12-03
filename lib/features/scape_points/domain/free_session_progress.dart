import 'package:scapematch/features/scape_points/domain/scape_wallet.dart';

/// Meta da barra até a sessão grátis, em pontos.
///
/// PLACEHOLDER. Meta pendente de definição do Nícolas.
///
/// Não existe limiar de "sessão grátis" no banco, nas migrations nem no
/// domínio. Os pontos pagam a parte da sala (em dinheiro, em pontos ou nos
/// dois) e o preço muda de sala para sala. `redeem_min_points` nasceu em
/// 1.000 e a regra de 24/11/2026 zerou esse mínimo: qualquer saldo positivo
/// vale. Este 1.000 não reinstala aquela regra. A barra só lê esta
/// constante até a meta real existir.
const int freeSessionPointsGoalPlaceholder = 1000;

/// Conta da barra. [goalPoints] vem de quem chama; a tela usa [of], que lê
/// só [freeSessionPointsGoalPlaceholder].
class FreeSessionProgress {
  const FreeSessionProgress({
    required this.currentPoints,
    required this.goalPoints,
  });

  factory FreeSessionProgress.of(int currentPoints) {
    return FreeSessionProgress(
      currentPoints: currentPoints,
      goalPoints: freeSessionPointsGoalPlaceholder,
    );
  }

  final int currentPoints;
  final int goalPoints;

  /// Saldo que a barra desenha. Negativo vira zero.
  int get shownPoints => currentPoints < 0 ? 0 : currentPoints;

  bool get hasGoal => goalPoints > 0;

  bool get reached => hasGoal && shownPoints >= goalPoints;

  int get remaining {
    if (!hasGoal || shownPoints >= goalPoints) return 0;
    return goalPoints - shownPoints;
  }

  /// De 0 a 1. Acima da meta continua cheia. Sem meta, fica vazia.
  double get fraction {
    if (!hasGoal) return 0;
    final value = shownPoints / goalPoints;
    if (value > 1) return 1;
    return value;
  }

  String get ratioLabel =>
      '${formatPoints(shownPoints)} / ${formatPoints(goalPoints)} pts';

  String get caption {
    if (!hasGoal) return 'A meta da sessão grátis ainda não foi definida.';
    if (reached) {
      return 'Sessão grátis liberada. Na hora de pagar a sala, escolha pagar com pontos.';
    }
    return 'Faltam ${formatPoints(remaining)} pts para sua sessão grátis';
  }

  String get semanticsLabel {
    final current = formatPoints(shownPoints);
    final goal = formatPoints(goalPoints);
    if (!hasGoal) {
      return '$current pontos. A meta da sessão grátis ainda não foi definida.';
    }
    if (reached) {
      return '$current de $goal pontos. Sessão grátis alcançada. Na hora de pagar a sala, escolha pagar com pontos.';
    }
    return '$current de $goal pontos. Faltam ${formatPoints(remaining)} pontos para a sessão grátis.';
  }
}
