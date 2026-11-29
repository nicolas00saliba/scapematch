import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/features/auth/presentation/auth_controller.dart';
import 'package:scapematch/features/auth/presentation/birth_date_gate.dart';
import 'package:scapematch/features/groups/domain/group_outcomes.dart';
import 'package:scapematch/features/groups/presentation/find_groups_view_model.dart';
import 'package:scapematch/features/groups/presentation/group_detail_view_model.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';
import 'package:scapematch/features/groups/presentation/my_groups_view_model.dart';
import 'package:scapematch/providers/repositories.dart';

/// Entra no grupo guardado. Limpa a intenção mesmo se a vaga sumiu.
Future<({String? groupId, String? notice})> consumePendingInvite(
  BuildContext context,
  WidgetRef ref,
) async {
  final store = ref.read(pendingInviteStoreProvider);
  final groupId = store.groupId;
  if (groupId == null) {
    return (groupId: null, notice: null);
  }
  await store.clear();
  if (!context.mounted) {
    return (groupId: groupId, notice: null);
  }
  final user = ref.read(authSessionProvider);
  if (user == null) {
    return (groupId: null, notice: null);
  }
  final allowed = await ensureAdultBirthDate(context, ref);
  if (!allowed) {
    return (groupId: groupId, notice: GroupMessages.birthDateRequiredToJoin);
  }
  final result = await ref
      .read(groupRepositoryProvider)
      .join(
        groupId,
        participantUserId: user.id,
        participantName: user.displayName,
      );
  ref.invalidate(findGroupsViewModelProvider);
  ref.invalidate(myGroupsViewModelProvider);
  ref.invalidate(groupDetailViewModelProvider(groupId));
  return switch (result) {
    JoinSuccess() => (groupId: groupId, notice: null),
    JoinFailure(:final reason) => (
      groupId: groupId,
      notice: switch (reason) {
        JoinFailureReason.full => GroupMessages.inviteBecameFull,
        JoinFailureReason.alreadyStarted => 'Este grupo já começou.',
        JoinFailureReason.alreadyJoined => null,
        JoinFailureReason.deadlinePassed => 'O prazo deste grupo acabou.',
        JoinFailureReason.birthDateRequired =>
          GroupMessages.birthDateRequiredToJoin,
        JoinFailureReason.under18 => GroupMessages.joinFailure(reason),
        JoinFailureReason.companionBirthDateRequired =>
          GroupMessages.companionBirthDateRequiredToJoin,
        _ => 'Não foi possível entrar neste grupo.',
      },
    ),
  };
}
