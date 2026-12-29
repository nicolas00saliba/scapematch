import 'package:scapematch/features/groups/domain/game_type.dart';
import 'package:scapematch/features/news/domain/news_item.dart';

/// Filtra o feed pela cidade e, se houver, pela categoria.
///
/// Sem cidade (nulo ou vazio) a lista fica vazia, para ninguém listar o
/// país inteiro por engano. A Home não usa esse caminho: sem escolha salva
/// a cidade é Curitiba. A ordem é a mais recente primeiro. Empate de
/// horário desempata pelo id, para o teste não depender da ordem em que a
/// lista foi montada.
List<NewsItem> filterNews(
  List<NewsItem> items, {
  required String? cityId,
  NewsCategory? category,
  DateTime? now,
}) {
  if (cityId == null || cityId.isEmpty) {
    return const [];
  }
  final filtered =
      [
        for (final item in items)
          if (item.cityId == cityId &&
              (category == null || item.category == category) &&
              (now == null || !item.endedAt(now)))
            item,
      ]..sort((a, b) {
        final byDate = b.publishedAt.compareTo(a.publishedAt);
        if (byDate != 0) {
          return byDate;
        }
        return a.id.compareTo(b.id);
      });
  return List.unmodifiable(filtered);
}

/// A Home usa o seletor de jogo. [GameTypes.all] devolve a lista como veio.
List<NewsItem> filterNewsByGameType(List<NewsItem> items, String gameTypeId) {
  if (gameTypeId == GameTypes.all) {
    return List<NewsItem>.unmodifiable(items);
  }
  return List<NewsItem>.unmodifiable([
    for (final item in items)
      if (item.gameType == gameTypeId) item,
  ]);
}
