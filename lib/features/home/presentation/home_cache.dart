import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/features/auth/presentation/auth_controller.dart';
import 'package:scapematch/features/catalog/presentation/other_houses_section.dart';
import 'package:scapematch/features/groups/presentation/find_groups_view_model.dart';
import 'package:scapematch/features/groups/presentation/my_groups_view_model.dart';

/// Casas, salas e novidades da Home são catálogo público. O P0 tirou o
/// `autoDispose` para a aba não piscar ao voltar. Esses três ficam.
///
/// Grupos e outras casas mudam com a pessoa: a cadeira em que ela aparece
/// e o pedido "quero jogar aqui".

/// Login e logout. Não mexe no catálogo público.
void refreshHomeSessionCache(Ref ref) {
  ref.invalidate(findGroupsViewModelProvider);
  ref.invalidate(otherHousesProvider);
}

/// Entrar ou sair de um grupo. A vitrine de salas não depende da cadeira.
void refreshHomeAfterMembership(Ref ref) {
  ref.invalidate(findGroupsViewModelProvider);
  ref.invalidate(myGroupsViewModelProvider);
}

extension HomeCacheOnWidget on WidgetRef {
  void refreshHomeAfterMembership() {
    invalidate(findGroupsViewModelProvider);
    invalidate(myGroupsViewModelProvider);
  }
}

/// Fica vivo com o app. Sem esta escuta, o cache do P0 sobrevive ao
/// login e ao logout com a pessoa errada na cadeira.
final homeSessionCacheProvider = Provider<void>((ref) {
  ref.listen(authSessionProvider, (previous, next) {
    if (previous?.id == next?.id) {
      return;
    }
    refreshHomeSessionCache(ref);
  });
});
