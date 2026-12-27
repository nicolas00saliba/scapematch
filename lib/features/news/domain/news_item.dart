import 'package:scapematch/features/groups/domain/game_type.dart';

/// Categoria do feed. Os nomes na tela ficam em `news_labels.dart`.
enum NewsCategory { newRoom, schedule, promotion, event }

/// Desenho do app quando não há arquivo de imagem.
///
/// [category] usa o ícone da categoria. [coffee] é o degradê com xícara,
/// para a notícia do combo de café não reaproveitar a foto da biblioteca.
enum NewsIllustration { category, coffee }

/// De onde a notícia diz que veio. Ainda não há coleta de verdade.
enum NewsSourceKind { website, instagram, manual }

/// Uma novidade de escape room, pronta para a tela desenhar.
///
/// O nome da casa e o da cidade já vêm copiados, no mesmo espírito do grupo.
/// A tela não junta tabelas. Uma fonte real preenche o mesmo objeto.
class NewsItem {
  const NewsItem({
    required this.id,
    required this.title,
    required this.summary,
    required this.category,
    required this.houseName,
    this.houseId = '',
    required this.cityId,
    required this.cityName,
    required this.publishedAt,
    required this.sourceKind,
    this.image,
    this.illustration = NewsIllustration.category,
    this.sourceUrl,
    this.gameType = GameTypes.escapeRoom,
    this.carouselRank,
    this.startsAt,
    this.endsAt,
    this.location,
    this.eventUrl,
  });

  final String id;
  final String title;
  final String summary;
  final NewsCategory category;
  final String houseName;

  /// Id da casa no catálogo. Vazio não vira link.
  final String houseId;
  final String cityId;
  final String cityName;

  /// Caminho de asset (`assets/...`) ou URL `http(s)`. Vazio gera uma
  /// ilustração no código. A tela trata os dois formatos.
  final String? image;

  /// Qual degradê desenhar quando [image] é nula.
  final NewsIllustration illustration;

  final DateTime publishedAt;

  /// Endereço de origem, quando a fonte tiver um. Pode ser fictício.
  final String? sourceUrl;

  final NewsSourceKind sourceKind;

  /// Gênero da notícia, no mesmo id de [GameTypes]. Uma fonte real preenche
  /// este campo. Sem ele, a notícia conta como escape room.
  final String gameType;

  /// Posição no carrossel da Home. Nulo não entra na seleção do Admin.
  final int? carouselRank;

  /// Início do evento. Nulo quando a novidade não marca data.
  final DateTime? startsAt;

  /// Fim do evento. Depois disso a novidade sai do feed público.
  final DateTime? endsAt;

  /// Local informado pela casa. Nulo quando não há.
  final String? location;

  /// Link da casa ou do evento. Nulo quando só existe o link de origem.
  final String? eventUrl;

  /// Verdadeiro quando [endsAt] já passou em [now].
  bool endedAt(DateTime now) {
    final end = endsAt;
    return end != null && end.isBefore(now);
  }
}
