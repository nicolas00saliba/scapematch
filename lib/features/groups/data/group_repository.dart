import 'package:dominio/dominio.dart';
import 'package:scapematch/features/groups/domain/create_group_request.dart';
import 'package:scapematch/features/groups/domain/entry_filters.dart';
import 'package:scapematch/features/payments/data/card_payment_flow.dart';
import 'package:scapematch/features/payments/domain/card_installments.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/domain/group_outcomes.dart';
import 'package:scapematch/features/groups/domain/party_companion.dart';

/// Reads and changes groups.
///
/// The screens depend on this interface, not on the fake lists. A Supabase
/// implementation can replace the fake repository later and the pages stay.
abstract class GroupRepository {
  Future<List<Group>> listByCity(String cityId, {bool almostFullOnly = false});

  Future<Group?> getById(String id);

  /// Adds the person immediately. There is no organizer approval step.
  /// See docs/DECISOES.md. A future Supabase implementation must do the
  /// seat check and the insert in one database transaction.
  ///
  /// [markAsLocalUser] is the session flag the sample UI still reads.
  /// Tests that seat a second person pass false.
  /// Entra na fila quando o grupo está cheio. Nulo quando a pessoa foi anotada.
  Future<String?> joinWaitlist({
    required String groupId,
    required String userId,
    required String displayName,
  });

  /// Aceita a oferta da fila, se ainda estiver no prazo.
  Future<JoinResult> acceptWaitlist({
    required String groupId,
    required String userId,
    required String displayName,
  });

  /// Recusa a oferta e passa a vaga para a próxima pessoa.
  Future<void> declineWaitlist({
    required String groupId,
    required String userId,
  });

  /// Cobra a parte de quem já está na cadeira. Não cobra quem ainda não entrou.
  ///
  /// Cartão já salvo entra só com [savedCardId]. Número, CVV e validade
  /// não passam por aqui: um cartão novo usa [payWithNewCard].
  Future<PayShareResult> payShare(
    String groupId, {
    required String userId,
    required PaymentMethodKind kind,
    String? savedCardId,
    int points = 0,
    int installments = 1,
    int? expectedAmountCents,

    /// Cadeira de um convidado. Quem paga é [userId], a vaga é desta cadeira.
    String? memberId,
  });

  /// Cotação de 1x a 3x. A demonstração devolve a grade local, sem juro inventado.
  Future<List<CardInstallmentOption>> quoteCardInstallments(
    int principalCents,
  ) {
    return Future.value(cardInstallmentOptions(principalCents: principalCents));
  }

  /// Tokeniza em `tokenize-card` e cobra em `create-charge` com o id devolvido.
  /// A demonstração não cobra.
  Future<PayShareResult> payWithNewCard(
    String groupId, {
    required String userId,
    required CardDraft card,
    int installments = 1,
    int? expectedAmountCents,
    int points = 0,
    String? memberId,
  }) {
    return Future.value(
      const PayShareFailure(PayShareFailureReason.unavailable),
    );
  }

  /// Senta um convidado sem conta. Só um integrante do grupo chama isto.
  /// A vaga só conta como ocupada no público depois do pagamento.
  Future<AddGuestResult> addGuest(
    String groupId, {
    required String actorUserId,
    required String name,
    int? guestAge,
    String? guestGender,
    String? guestExperience,
    String? guestLanguage,
    String? guestPlayStyle,
  });

  /// Tira o convidado que este integrante adicionou.
  ///
  /// Pago no prazo: pede o reembolso só dessa vaga. Fora do prazo a vaga
  /// sai sem reembolso, igual a [leave].
  Future<RemoveMemberResult> removeGuest(
    String groupId, {
    required String actorUserId,
    required String memberId,
  });

  /// Centavos da vaga do convidado se o cancelamento devolver dinheiro.
  /// Nulo sem reembolso, fora do prazo, ou se [memberId] não for deste usuário.
  Future<int?> previewGuestRefund(
    String groupId, {
    required String userId,
    required String memberId,
  }) {
    return Future.value(null);
  }

  Future<JoinResult> join(
    String groupId, {
    required String participantUserId,
    required String participantName,
    bool markAsLocalUser = true,
  });

  /// Senta o líder e os amigos numa escrita só.
  ///
  /// Se faltar vaga, ou se alguém da turma não puder entrar, ninguém senta.
  /// Cada pessoa paga a própria parte depois, pelo [payShare] que já existe.
  /// No Supabase isto é `join_group_with_party`, que trava a linha do grupo.
  Future<JoinResult> joinParty(
    String groupId, {
    required String leaderUserId,
    required String leaderName,
    required List<PartyCompanion> companions,
  });

  Future<CreateGroupResult> create(CreateGroupRequest request);

  /// Groups this account created or joined, including ones they left and
  /// ones the organizer cancelled. The find-a-group list does not use this.
  Future<List<Group>> listForUser(String userId);

  Future<ConfirmAttendanceResult> confirmAttendance(
    String groupId, {
    required String userId,
  });

  /// The creator cannot leave. They delete the group instead.
  Future<LeaveGroupResult> leave(String groupId, {required String userId});

  /// Centavos que voltam se [userId] sair agora com o pagamento capturado
  /// e ainda dentro do prazo. Nulo quando não há reembolso em dinheiro.
  /// A taxa de pagamento já saiu desse número.
  Future<int?> previewLeaveRefund(String groupId, {required String userId});

  /// Fecha o grupo com quem já está sentado, se chegou no mínimo da sala.
  Future<CloseGroupResult> closeWithFewer(
    String groupId, {
    required String userId,
  });

  /// Cancels the event for everyone and refunds every active seat in full.
  Future<DeleteGroupResult> deleteGroup(
    String groupId, {
    required String userId,
  });

  /// Organizer removes one other person. That seat is refunded in full.
  Future<RemoveMemberResult> removeMember(
    String groupId, {
    required String actorUserId,
    required String memberId,
  });

  Future<EditGroupResult> edit(
    String groupId, {
    required String actorUserId,
    required int totalSpots,
    required String note,
    int? minimumSpots,
    GroupEntryRules? entryRules,
  });
}
