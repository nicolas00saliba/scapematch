import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/features/catalog/domain/catalog_search.dart';
import 'package:scapematch/features/cities/presentation/selected_city_controller.dart';
import 'package:scapematch/features/groups/domain/game_type.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/presentation/group_search_filters.dart';
import 'package:scapematch/features/groups/presentation/selected_game_type_controller.dart';
import 'package:scapematch/providers/repositories.dart';

/// Texto da busca compacta da Home. Não dispara outra ida ao repositório.
///
/// AutoDispose: a busca zera quando a Home sai da árvore. A lista da cidade
/// fica em [findGroupsViewModelProvider], que sobrevive à troca de aba.
class GroupSearchController extends Notifier<String> {
  @override
  String build() => '';

  void setQuery(String value) {
    if (state == value) {
      return;
    }
    state = value;
  }
}

final groupSearchQueryProvider =
    NotifierProvider.autoDispose<GroupSearchController, String>(
      GroupSearchController.new,
    );

/// Lista da cidade.
///
/// A busca por texto fica em [filteredGroupsProvider], para cada letra não
/// esperar de novo o repositório.
class FindGroupsViewModel extends AsyncNotifier<List<Group>> {
  @override
  Future<List<Group>> build() {
    final cityId = ref.watch(selectedCityIdProvider);
    return ref.watch(groupRepositoryProvider).listByCity(cityId);
  }
}

/// A lista fica na memória da sessão. Voltar para a Home não espera de
/// novo o repositório; cidade, tipo e o gesto de atualizar é que relêem.
final findGroupsViewModelProvider =
    AsyncNotifierProvider<FindGroupsViewModel, List<Group>>(
      FindGroupsViewModel.new,
    );

/// A lista da cidade com o texto da busca aplicado em memória.
///
/// Também é autoDispose. Um provider comum seguraria
/// [groupSearchQueryProvider] vivo para sempre, e a Home recriada
/// mostraria a lista filtrada com o campo vazio.
final filteredGroupsProvider = Provider.autoDispose<AsyncValue<List<Group>>>((
  ref,
) {
  final query = ref.watch(groupSearchQueryProvider);
  final gameTypeId = ref.watch(selectedGameTypeIdProvider);
  final entryFilters = ref.watch(groupSearchFiltersProvider);
  return ref
      .watch(findGroupsViewModelProvider)
      .whenData(
        (groups) => filterGroupsByEntrySearch(
          filterGroupsByGameType(
            filterGroupsByText(groups, query),
            gameTypeId,
          ),
          entryFilters,
        ),
      );
});

/// Todos devolve a lista. Outro id fica só com os grupos daquele tipo.
List<Group> filterGroupsByGameType(List<Group> groups, String gameTypeId) {
  if (gameTypeId == GameTypes.all) {
    return groups;
  }
  return [
    for (final group in groups)
      if (group.gameType == gameTypeId) group,
  ];
}

/// Grupo se formando agora: sessão ainda futura, aberto e faltando 1 ou 2.
///
/// O celular usa isso no lugar da lista inteira quando a busca está vazia.
/// Sessão que já começou não entra. Grupo fechado ou com 3+ vagas também não.
List<Group> filterGroupsHappeningAndClosing(List<Group> groups, DateTime now) {
  return [
    for (final group in groups)
      if (!group.isCancelled &&
          now.isBefore(group.startsAt) &&
          group.isAlmostFull)
        group,
  ];
}

/// Casa, sala ou bairro. Texto vazio devolve a mesma lista.
/// Acento e maiúsculas não separam, como na busca de cidade.
List<Group> filterGroupsByText(List<Group> groups, String query) {
  if (query.trim().isEmpty) {
    return groups;
  }
  return [
    for (final group in groups)
      if (matchesFoldedQuery(
        '${group.roomName} ${group.houseName} ${group.neighborhood}',
        query,
      ))
        group,
  ];
}
