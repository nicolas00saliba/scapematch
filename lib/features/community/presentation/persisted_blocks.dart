import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/features/auth/presentation/auth_controller.dart';
import 'package:scapematch/features/community/domain/community_board.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/social/presentation/social_providers.dart';
import 'package:scapematch/providers/repositories.dart';

/// No modo real, a lista de bloqueios vem do repositório. A demonstração
/// continua só com o [CommunityBoard] em memória.
bool persistedBlocksPending(WidgetRef ref) {
  final viewer = ref.watch(authSessionProvider);
  if (viewer == null) {
    return false;
  }
  if (!ref.watch(backendPlanProvider).connectsSupabase) {
    return false;
  }
  final social = ref.watch(socialViewProvider);
  return !social.hasValue && !social.hasError;
}

/// Esconde o grupo quando a pessoa bloqueou alguém que ainda ocupa cadeira.
///
/// Depois de reiniciar o app, [CommunityBoard.blocks] nasce vazio. No modo
/// real a tela também lê os bloqueios já gravados em [socialViewProvider].
bool groupHiddenFromHome(WidgetRef ref, Group group) {
  final viewer = ref.watch(authSessionProvider);
  if (viewer == null) {
    return false;
  }
  ref.watch(communityTickProvider);
  final board = ref.watch(communityBoardProvider);
  if (board.hiddenFromHome(viewer.id, group)) {
    return true;
  }
  if (!ref.watch(backendPlanProvider).connectsSupabase) {
    return false;
  }
  final blocked = ref.watch(socialViewProvider).asData?.value?.blocked;
  if (blocked == null || blocked.isEmpty) {
    return false;
  }
  final blockedIds = {for (final card in blocked) card.userId};
  for (final person in group.participants) {
    if (!person.occupiesSeat) {
      continue;
    }
    final userId = person.userId;
    if (userId != null && blockedIds.contains(userId)) {
      return true;
    }
  }
  return false;
}
