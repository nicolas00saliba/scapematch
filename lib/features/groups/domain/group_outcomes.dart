import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/payments/domain/live_charge.dart';

/// Results of "enter group" and "create group".
///
/// They are plain values, not exceptions, because a full group or a group
/// that does not fit the room is a normal answer — not a crash.
sealed class JoinResult {
  const JoinResult();
}

final class JoinSuccess extends JoinResult {
  const JoinSuccess(this.group);

  final Group group;
}

final class JoinFailure extends JoinResult {
  const JoinFailure(this.reason, {this.detail});

  final JoinFailureReason reason;

  /// Texto pronto, quando a falha nomeia quem impediu a turma de entrar.
  final String? detail;
}

enum JoinFailureReason {
  notFound,
  full,
  alreadyJoined,
  alreadyStarted,
  overlapsAnotherGroup,
  membershipClosed,
  groupCancelled,
  sessionEnded,
  blocked,
  restricted,
  seatReserved,
  offerExpired,

  /// A turma inteira não cabe. Nenhuma cadeira foi ocupada.
  partyDoesNotFit,

  /// Alguém da turma não é amigo aceito de quem está entrando.
  companionNotFriend,

  /// Alguém da turma não pode sentar (horário, bloqueio ou cadeira antiga).
  companionUnavailable,

  /// O prazo de confirmar passou e o grupo não confirmou.
  deadlinePassed,

  /// O perfil ainda não tem data de nascimento.
  birthDateRequired,

  /// A data informada no perfil é de menor de 13 anos.
  under18,

  /// Conta de 13 a 17 anos sem responsável legal.
  guardianRequired,

  /// Alguém da turma ainda não tem data de nascimento.
  companionBirthDateRequired,

  /// O grupo tem filtro e o perfil não informou ou não combina.
  entryMismatch,
}

sealed class CreateGroupResult {
  const CreateGroupResult();
}

final class CreateGroupSuccess extends CreateGroupResult {
  const CreateGroupSuccess(this.group);

  final Group group;
}

final class CreateGroupFailure extends CreateGroupResult {
  const CreateGroupFailure(this.reason);

  final CreateGroupFailureReason reason;
}

enum CreateGroupFailureReason {
  unknownSelection,
  belowMinimum,
  belowRoomMinimum,
  exceedsRoomCapacity,

  /// Another group already occupies this room at this start time.
  duplicateSession,

  /// A agenda da casa, fora do EscapeMatch, já ocupa este horário.
  houseCalendarBusy,
  alreadyStarted,
  tooCloseToStart,
  overlapsAnotherGroup,

  /// A turma preencheria o grupo inteiro e não sobraria vaga aberta.
  crewLeavesNoOpenSeat,
  companionNotFriend,
  companionUnavailable,

  /// A casa aprovada ainda não tem conta de recebimento.
  payoutPending,

  /// A sala não tem preço publicado.
  priceUnavailable,

  /// O perfil ainda não tem data de nascimento.
  birthDateRequired,

  /// A data informada no perfil é de menor de 13 anos.
  under18,

  /// Conta de 13 a 17 anos sem responsável legal.
  guardianRequired,

  /// Alguém da turma ainda não tem data de nascimento.
  companionBirthDateRequired,

  /// A faixa ou os critérios do filtro não são válidos.
  entryRulesInvalid,

  /// Quem cria o grupo não combina com o próprio filtro.
  entryMismatch,

  /// O servidor recusou porque a conta passou do limite desta hora.
  rateLimited,
}

sealed class ConfirmAttendanceResult {
  const ConfirmAttendanceResult();
}

final class ConfirmAttendanceSuccess extends ConfirmAttendanceResult {
  const ConfirmAttendanceSuccess(this.group);

  final Group group;
}

final class ConfirmAttendanceFailure extends ConfirmAttendanceResult {
  const ConfirmAttendanceFailure(this.reason);

  final ConfirmAttendanceFailureReason reason;
}

enum ConfirmAttendanceFailureReason {
  notFound,
  notMember,
  groupCancelled,
  sessionEnded,
  paymentRequired,
}

sealed class LeaveGroupResult {
  const LeaveGroupResult();
}

final class LeaveGroupSuccess extends LeaveGroupResult {
  const LeaveGroupSuccess(this.group);

  final Group group;
}

final class LeaveGroupFailure extends LeaveGroupResult {
  const LeaveGroupFailure(this.reason);

  final LeaveGroupFailureReason reason;
}

enum LeaveGroupFailureReason {
  notFound,
  notMember,
  creatorMustDelete,
  groupCancelled,
  sessionEnded,
}

sealed class DeleteGroupResult {
  const DeleteGroupResult();
}

final class DeleteGroupSuccess extends DeleteGroupResult {
  const DeleteGroupSuccess(this.group);

  final Group group;
}

final class DeleteGroupFailure extends DeleteGroupResult {
  const DeleteGroupFailure(this.reason);

  final DeleteGroupFailureReason reason;
}

sealed class CloseGroupResult {
  const CloseGroupResult();
}

final class CloseGroupSuccess extends CloseGroupResult {
  const CloseGroupSuccess(this.group);

  final Group group;
}

final class CloseGroupFailure extends CloseGroupResult {
  const CloseGroupFailure(this.reason);

  final CloseGroupFailureReason reason;
}

enum CloseGroupFailureReason {
  notFound,
  notCreator,
  alreadyCancelled,
  sessionStarted,
  belowRoomMinimum,
  alreadyPlannedSize,
  staysOpen,
}

enum DeleteGroupFailureReason {
  notFound,
  notCreator,
  alreadyCancelled,
  sessionStarted,
  sessionEnded,
  tooCloseToDelete,
}

sealed class RemoveMemberResult {
  const RemoveMemberResult();
}

final class RemoveMemberSuccess extends RemoveMemberResult {
  const RemoveMemberSuccess(this.group);

  final Group group;
}

final class RemoveMemberFailure extends RemoveMemberResult {
  const RemoveMemberFailure(this.reason);

  final RemoveMemberFailureReason reason;
}

enum RemoveMemberFailureReason {
  notFound,
  notCreator,
  memberNotFound,
  cannotRemoveCreator,
  groupCancelled,
  sessionStarted,
  sessionEnded,
}

sealed class EditGroupResult {
  const EditGroupResult();
}

final class EditGroupSuccess extends EditGroupResult {
  const EditGroupSuccess(this.group);

  final Group group;
}

final class EditGroupFailure extends EditGroupResult {
  const EditGroupFailure(this.reason);

  final EditGroupFailureReason reason;
}

enum EditGroupFailureReason {
  notFound,
  notCreator,
  belowOccupancy,
  belowMinimum,
  belowRoomMinimum,
  exceedsRoomCapacity,
  noteTooLong,
  groupCancelled,
  sessionEnded,

  /// A faixa ou os critérios do filtro não são válidos.
  entryRulesInvalid,

  /// O filtro novo não combina com quem já está no grupo.
  entryMismatch,
}

sealed class PayShareResult {
  const PayShareResult();
}

final class PayShareSuccess extends PayShareResult {
  const PayShareSuccess(this.group, {this.charge});

  final Group group;

  /// Cobrança do PagBank. Nula no pagamento simulado da demonstração.
  final LiveCharge? charge;
}

final class PayShareFailure extends PayShareResult {
  const PayShareFailure(this.reason, {this.message});

  final PayShareFailureReason reason;

  /// Texto já seguro para a pessoa. Nulo quando a demonstração não cobra.
  final String? message;
}

enum PayShareFailureReason {
  notFound,
  notSeated,
  alreadyPaid,
  groupCancelled,
  unavailable,
}

sealed class AddGuestResult {
  const AddGuestResult();
}

final class AddGuestSuccess extends AddGuestResult {
  const AddGuestSuccess(this.group);

  final Group group;
}

final class AddGuestFailure extends AddGuestResult {
  const AddGuestFailure(this.reason);

  final AddGuestFailureReason reason;
}

enum AddGuestFailureReason {
  notFound,
  notMember,
  full,
  invalidName,
  groupCancelled,
  sessionStarted,
  sessionEnded,
  deadlinePassed,
  unavailable,
  entryMismatch,
}

class GroupNotFoundException implements Exception {
  GroupNotFoundException(this.groupId);

  final String groupId;

  @override
  String toString() => 'Group not found: $groupId';
}
