import 'package:dominio/dominio.dart';
import 'package:scapematch/features/scape_points/domain/scape_wallet.dart';

/// Leitura do catálogo antes de escolher a sala mais barata.
enum RoomPriceRead { loading, failed, ready }

/// O que a barra pode mostrar. Sem preço confirmado não há meta,
/// então o cartão verde de sala liberada não aparece.
enum FreeSessionQuoteKind { loading, failed, empty, ready }

class FreeSessionQuote {
  const FreeSessionQuote.loading()
    : kind = FreeSessionQuoteKind.loading,
      goalPoints = null;

  const FreeSessionQuote.failed()
    : kind = FreeSessionQuoteKind.failed,
      goalPoints = null;

  const FreeSessionQuote.empty()
    : kind = FreeSessionQuoteKind.empty,
      goalPoints = null;

  const FreeSessionQuote.ready(this.goalPoints)
    : kind = FreeSessionQuoteKind.ready;

  final FreeSessionQuoteKind kind;
  final int? goalPoints;
}

/// Menor preço por pessoa, em centavos, entre as salas com preço positivo.
/// Nulo quando nenhuma sala entra na conta.
int? cheapestRoomPriceCents(Iterable<int> priceCents) {
  int? cheapest;
  for (final price in priceCents) {
    if (price <= 0) continue;
    if (cheapest == null || price < cheapest) cheapest = price;
  }
  return cheapest;
}

/// Pontos para cobrir [priceCents]. Usa [pointsFromCents]: centavos
/// divididos pelo valor do ponto (`point_value_cents`, hoje 1).
/// Valor de ponto inválido ou preço vazio devolve nulo, sem exceção.
int? freeSessionGoalPoints({
  required int? priceCents,
  required int pointValueCents,
}) {
  if (priceCents == null || priceCents <= 0 || pointValueCents <= 0) {
    return null;
  }
  final points = pointsFromCents(priceCents, pointValueCents);
  if (points <= 0) return null;
  return points;
}

/// Meta a partir da leitura do catálogo. Carregando e falha não viram meta.
/// Lista vazia ou só com preço inválido também não.
FreeSessionQuote quoteFreeSession({
  required RoomPriceRead read,
  required Iterable<int> priceCents,
  required int pointValueCents,
}) {
  switch (read) {
    case RoomPriceRead.loading:
      return const FreeSessionQuote.loading();
    case RoomPriceRead.failed:
      return const FreeSessionQuote.failed();
    case RoomPriceRead.ready:
      final goal = freeSessionGoalPoints(
        priceCents: cheapestRoomPriceCents(priceCents),
        pointValueCents: pointValueCents,
      );
      if (goal == null) return const FreeSessionQuote.empty();
      return FreeSessionQuote.ready(goal);
  }
}

/// Conta da barra. [goalPoints] é o preço da sala mais barata em pontos.
class FreeSessionProgress {
  const FreeSessionProgress({
    required this.currentPoints,
    required this.goalPoints,
  });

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
    if (!hasGoal) return '';
    if (reached) {
      return 'Sala grátis liberada. Na hora de pagar, escolha pagar com pontos.';
    }
    return 'Faltam ${formatPoints(remaining)} pts para jogar sua sala grátis';
  }

  String get semanticsLabel {
    final current = formatPoints(shownPoints);
    final goal = formatPoints(goalPoints);
    if (!hasGoal) return '$current pontos.';
    if (reached) {
      return '$current de $goal pontos. Sala grátis alcançada. Na hora de pagar, escolha pagar com pontos.';
    }
    return '$current de $goal pontos. Faltam ${formatPoints(remaining)} pontos para jogar sua sala grátis.';
  }
}
