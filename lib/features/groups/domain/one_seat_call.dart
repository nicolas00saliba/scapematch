import 'package:scapematch/core/formatting/session_format.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/domain/group_phase.dart';

/// Chamada só quando falta exatamente 1 pessoa para o mínimo do host
/// e o prazo de confirmação ainda está aberto.
class OneSeatCall {
  const OneSeatCall(this.confirmBy);

  /// Prazo gravado do grupo, ou a regra já usada quando ele não tem data.
  final DateTime confirmBy;

  static const badge = 'Falta 1 para confirmar';
  static const button = 'Garantir a última vaga';

  String get deadline => 'confirma até ${formatSession(confirmBy)}';
}

/// Nulo quando o grupo não está a uma pessoa do mínimo, já confirmou,
/// lotou, cancelou ou o prazo passou. Não inventa vaga nem data.
OneSeatCall? oneSeatCallFor(Group group, DateTime now) {
  if (group.isCancelled || group.isConfirmed) return null;
  if (group.spotsUntilConfirm != 1) return null;
  if (group.openSeats < 1) return null;
  if (group.phaseAt(now) != GroupPhase.forming) return null;
  if (!now.isBefore(group.startsAt)) return null;
  if (!now.isBefore(group.closesAtResolved)) return null;
  return OneSeatCall(group.closesAtResolved);
}
