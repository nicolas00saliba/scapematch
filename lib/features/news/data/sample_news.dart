import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/features/groups/domain/game_type.dart';
import 'package:scapematch/features/news/domain/news_item.dart';

/// Ids estáveis para os testes do feed.
abstract final class SampleNewsIds {
  static const cwbBiblioteca = 'news-cwb-biblioteca';
  static const cwbCofreHorario = 'news-cwb-cofre-horario';
  static const cwbOperaPromo = 'news-cwb-opera-promo';
  static const cwbRanking = 'news-cwb-ranking';
  static const cwbGrade = 'news-cwb-grade';
  static const cwbAniversario = 'news-cwb-aniversario';
  static const cwbNoite = 'news-cwb-noite';
  static const cwbEgito = 'news-cwb-egito';
  static const cwbCombo = 'news-cwb-combo';
  static const spLinha = 'news-sp-linha';
  static const spPromo = 'news-sp-promo';
  static const rjEncontro = 'news-rj-encontro';
  static const rjHorario = 'news-rj-horario';
  static const bhPromo = 'news-bh-promo';
  static const poaEvento = 'news-poa-evento';
}

/// Notícias da demonstração sobre casas parceiras.
///
/// O texto repete o que o site oficial publica. Datas são relativas a [now].
/// Não há preço, horário ou promoção que o site não tenha escrito.
List<NewsItem> buildSampleNews(DateTime now) {
  const curitiba = 'Curitiba';
  const arapoti = 'Arapoti';
  const londrina = 'Londrina';
  const floripa = 'Florianópolis';
  const santaCruz = 'Santa Cruz do Sul';
  const santaMaria = 'Santa Maria';

  return [
    _item(
      id: SampleNewsIds.cwbBiblioteca,
      title: 'Viagem ao Quarto de Andy',
      summary:
          'Enquanto separava brinquedos para doação, Andy colocou um favorito '
          'na caixa errada. A sala é da Minos Escape Room, no Centro de Curitiba.',
      category: NewsCategory.newRoom,
      houseName: 'Minos Escape Room',
      cityId: SampleIds.curitiba,
      cityName: curitiba,
      image: 'assets/demo/parceiros/minos/andy.jpg',
      publishedAt: now.subtract(const Duration(hours: 2)),
      sourceKind: NewsSourceKind.website,
      sourceUrl: 'https://www.minosescaperoom.com.br/curitiba',
    ),
    _item(
      id: SampleNewsIds.cwbCofreHorario,
      title: 'Missão Ninja dura 60 minutos',
      summary:
          'A Ninja Escape Room, em Rebouças, publica a Missão Ninja para 2 a 8 '
          'jogadores, com 60 minutos. O segundo bloco do site também cita 3 a 8.',
      category: NewsCategory.schedule,
      houseName: 'Ninja Escape Room',
      cityId: SampleIds.curitiba,
      cityName: curitiba,
      image: 'assets/demo/parceiros/ninja/missao-ninja.jpg',
      publishedAt: now.subtract(const Duration(hours: 5)),
      sourceKind: NewsSourceKind.website,
      sourceUrl: 'https://ninjaescaperoom.com.br/',
    ),
    _item(
      id: SampleNewsIds.cwbOperaPromo,
      title: 'O Retorno de Billy, 60 minutos',
      summary:
          'A Minos descreve O Retorno de Billy como uma nova série dos jogos '
          'do sucessor de John Kramer. A duração publicada é de 60 minutos.',
      category: NewsCategory.event,
      houseName: 'Minos Escape Room',
      cityId: SampleIds.curitiba,
      cityName: curitiba,
      image: 'assets/demo/parceiros/minos/billy.jpg',
      publishedAt: now.subtract(const Duration(days: 1)),
      sourceKind: NewsSourceKind.website,
      sourceUrl: 'https://www.minosescaperoom.com.br/curitiba',
    ),
    _item(
      id: SampleNewsIds.cwbRanking,
      title: 'Três salas na Ninja Escape Room',
      summary:
          'O site lista Sayonara, Karen..., Missão Ninja e Incriminados pela '
          'Yakuza. Cada uma tem história, tempo e número de jogadores próprios.',
      category: NewsCategory.event,
      houseName: 'Ninja Escape Room',
      cityId: SampleIds.curitiba,
      cityName: curitiba,
      image: 'assets/demo/parceiros/ninja/yakuza.jpg',
      publishedAt: now.subtract(const Duration(hours: 3)),
      sourceKind: NewsSourceKind.website,
      sourceUrl: 'https://ninjaescaperoom.com.br/',
    ),
    _item(
      id: SampleNewsIds.cwbGrade,
      title: 'A grade desta versão é de exemplo',
      summary:
          'A Ninja Escape Room atende com agendamento. Os horários que o app '
          'de demonstração oferece não são a agenda publicada pela casa.',
      category: NewsCategory.schedule,
      houseName: 'Ninja Escape Room',
      cityId: SampleIds.curitiba,
      cityName: curitiba,
      publishedAt: now.subtract(const Duration(hours: 8)),
      sourceKind: NewsSourceKind.manual,
    ),
    _item(
      id: SampleNewsIds.cwbAniversario,
      title: 'O Colecionador, na Puzzle Room',
      summary:
          'A unidade do Centro de Curitiba publica O Colecionador para 3 a 10 '
          'jogadores, com 60 minutos. O endereço é Rua Visconde de Nácar, 743.',
      category: NewsCategory.event,
      houseName: 'Puzzle Room Escape Game',
      cityId: SampleIds.curitiba,
      cityName: curitiba,
      image: 'assets/demo/parceiros/puzzle/colecionador.jpg',
      publishedAt: now.subtract(const Duration(days: 2)),
      sourceKind: NewsSourceKind.website,
      sourceUrl: 'https://www.puzzleroom.com.br/cenarios-curitiba/',
    ),
    _item(
      id: SampleNewsIds.cwbNoite,
      title: 'Freak Circus, na Minos',
      summary:
          'Um número de mágica termina no Show dos Horrores. A Minos publica '
          '60 minutos para essa sala, na unidade do Centro.',
      category: NewsCategory.event,
      houseName: 'Minos Escape Room',
      cityId: SampleIds.curitiba,
      cityName: curitiba,
      image: 'assets/demo/parceiros/minos/freak.jpg',
      publishedAt: now.subtract(const Duration(hours: 6)),
      sourceKind: NewsSourceKind.website,
      sourceUrl: 'https://www.minosescaperoom.com.br/curitiba',
    ),
    _item(
      id: SampleNewsIds.cwbEgito,
      title: 'Hacker, na Puzzle Room',
      summary:
          'Kevin planeja um golpe em bancos e cartões. A sala de Curitiba é '
          'para 2 a 7 jogadores e dura 60 minutos.',
      category: NewsCategory.newRoom,
      houseName: 'Puzzle Room Escape Game',
      cityId: SampleIds.curitiba,
      cityName: curitiba,
      image: 'assets/demo/parceiros/puzzle/hacker.jpg',
      publishedAt: now.subtract(const Duration(days: 4)),
      sourceKind: NewsSourceKind.website,
      sourceUrl: 'https://www.puzzleroom.com.br/cenarios-curitiba/',
    ),
    _item(
      id: SampleNewsIds.cwbCombo,
      title: 'Acerto de Contas, na Puzzle Room',
      summary:
          'O Motoclube Larapius chega a Curitiba. A sala é para 4 a 10 '
          'jogadores, com 60 minutos.',
      category: NewsCategory.event,
      houseName: 'Puzzle Room Escape Game',
      cityId: SampleIds.curitiba,
      cityName: curitiba,
      image: 'assets/demo/parceiros/puzzle/acerto.jpg',
      publishedAt: now.subtract(const Duration(minutes: 30)),
      sourceKind: NewsSourceKind.website,
      sourceUrl: 'https://www.puzzleroom.com.br/cenarios-curitiba/',
    ),
    _item(
      id: SampleNewsIds.spLinha,
      title: 'Operação Volaris',
      summary:
          'A Escape Master, na Trindade, em Florianópolis, descreve uma série '
          'de desaparecimentos. A dificuldade publicada é 3,5/5.',
      category: NewsCategory.newRoom,
      houseName: 'Escape Master',
      cityId: 'florianopolis',
      cityName: floripa,
      image: 'assets/demo/parceiros/escapemaster/volaris.jpg',
      publishedAt: now.subtract(const Duration(days: 1)),
      sourceKind: NewsSourceKind.website,
      sourceUrl: 'https://escapemaster.com.br/',
    ),
    _item(
      id: SampleNewsIds.spPromo,
      title: 'Aniversariante joga de graça na Fábrica',
      summary:
          'Na Fábrica Escape Room, em Londrina, o aniversariante joga de graça '
          'levando 4 pagantes, na semana do aniversário. Sábado, domingo e '
          'feriado saem a R\$ 85; de segunda a sexta, a R\$ 75.',
      category: NewsCategory.promotion,
      houseName: 'Fábrica Escape Room',
      cityId: 'londrina',
      cityName: londrina,
      image: 'assets/demo/parceiros/fabrica/projeto-vector.jpg',
      publishedAt: now.subtract(const Duration(hours: 3)),
      sourceKind: NewsSourceKind.website,
      sourceUrl: 'https://fabricaescape.com.br/',
    ),
    _item(
      id: SampleNewsIds.rjEncontro,
      title: 'Gama Lab, em Arapoti',
      summary:
          'A Synapse publica Gama Lab como sala de sci-fi: 2 a 8 jogadores, '
          '90 minutos, R\$ 80 por pessoa, dificuldade média.',
      category: NewsCategory.newRoom,
      houseName: 'Synapse Escape Room',
      cityId: 'arapoti',
      cityName: arapoti,
      image: 'assets/demo/parceiros/synapse/gama-lab.jpg',
      publishedAt: now.subtract(const Duration(hours: 5)),
      sourceKind: NewsSourceKind.website,
      sourceUrl: 'https://synapseescaperoom.com.br/room.php',
    ),
    _item(
      id: SampleNewsIds.rjHorario,
      title: 'Boate 319, em Santa Cruz do Sul',
      summary:
          'A Escape Master descreve a Boate 319 como o sumiço de Polly. A '
          'dificuldade publicada é 4/5. A unidade fica na Rua Cedro, 319.',
      category: NewsCategory.schedule,
      houseName: 'Escape Master',
      cityId: 'santa-cruz-do-sul',
      cityName: santaCruz,
      image: 'assets/demo/parceiros/escapemaster/boate-319.jpg',
      publishedAt: now.subtract(const Duration(days: 2)),
      sourceKind: NewsSourceKind.website,
      sourceUrl: 'https://escapemaster.com.br/',
    ),
    _item(
      id: SampleNewsIds.bhPromo,
      title: 'Projeto Vector, 60 minutos',
      summary:
          'A Fábrica publica Projeto Vector como ficção científica, de 2 a 8 '
          'jogadores, com 60 minutos. O endereço é Rua Serra da Canastra, 657.',
      category: NewsCategory.event,
      houseName: 'Fábrica Escape Room',
      cityId: 'londrina',
      cityName: londrina,
      image: 'assets/demo/parceiros/fabrica/projeto-vector.jpg',
      publishedAt: now.subtract(const Duration(hours: 12)),
      sourceKind: NewsSourceKind.website,
      sourceUrl: 'https://fabricaescape.com.br/',
    ),
    _item(
      id: SampleNewsIds.poaEvento,
      title: 'Elementar, R\$ 78 por jogador',
      summary:
          'A Elementar Escape Room, em Santa Maria, cobra R\$ 78 por jogador. '
          'Projeto Arquivado recebe de 2 a 6; A Seleção, de 2 a 5. Cada sala '
          'dura 60 minutos.',
      category: NewsCategory.event,
      houseName: 'Elementar Escape Room',
      cityId: 'santa-maria',
      cityName: santaMaria,
      image: 'assets/demo/parceiros/elementar/projeto-arquivado.jpg',
      publishedAt: now.subtract(const Duration(hours: 26)),
      sourceKind: NewsSourceKind.website,
      sourceUrl: 'https://www.elementarescaperoom.com.br/',
    ),
    _item(
      id: 'news-bsb-passaporte',
      title: 'Passaporte de Férias',
      summary:
          'Jogue três vezes em janeiro e registre cada visita no site da casa. '
          'Na terceira visita, o jogador ganha 1 adesivo personalizado, 1 foto '
          'do Escape Photo e 1 selo digital. As três visitas devem acontecer em janeiro.',
      category: NewsCategory.event,
      houseName: '60 Minutos Píer 21',
      cityId: 'brasilia-df',
      cityName: 'Brasília',
      image: 'assets/images/venues/60minutos-news.jpg',
      publishedAt: DateTime.utc(2026, 12, 21, 20, 50),
      sourceKind: NewsSourceKind.instagram,
      sourceUrl: 'https://www.instagram.com/60minutos.escape/',
      startsAt: DateTime.utc(2027, 1, 1, 3),
      endsAt: DateTime.utc(2027, 2, 1, 2, 59, 59),
      location: 'Píer 21, ParkShopping e Taguatinga, Brasília',
      eventUrl: 'https://www.60minutosescape.com/',
    ),
    _item(
      id: 'news-rp-passaporte',
      title: 'Passaporte de Férias',
      summary:
          'Jogue três vezes em janeiro e registre cada visita no site da casa. '
          'Na terceira visita, o jogador ganha 1 adesivo personalizado, 1 foto '
          'do Escape Photo e 1 selo digital. As três visitas devem acontecer em janeiro.',
      category: NewsCategory.event,
      houseName: '60 Minutos Santa Úrsula',
      cityId: 'ribeirao-preto-sp',
      cityName: 'Ribeirão Preto',
      image: 'assets/images/venues/60minutos-news.jpg',
      publishedAt: DateTime.utc(2026, 12, 21, 20, 50),
      sourceKind: NewsSourceKind.instagram,
      sourceUrl: 'https://www.instagram.com/60minutos.escape/',
      startsAt: DateTime.utc(2027, 1, 1, 3),
      endsAt: DateTime.utc(2027, 2, 1, 2, 59, 59),
      location: 'Shopping Santa Úrsula, Ribeirão Preto',
      eventUrl: 'https://www.60minutosescape.com/',
    ),
    _item(
      id: 'news-bsb-expirado',
      title: 'Evento já encerrado',
      summary: 'Novidade de teste que já passou e não deve aparecer no feed.',
      category: NewsCategory.event,
      houseName: '60 Minutos Píer 21',
      cityId: 'brasilia-df',
      cityName: 'Brasília',
      publishedAt: DateTime.utc(2026, 12, 18, 15),
      sourceKind: NewsSourceKind.manual,
      startsAt: DateTime.utc(2026, 12, 18, 12),
      endsAt: DateTime.utc(2026, 12, 20, 23),
      location: 'ParkShopping, Brasília',
    ),
  ];
}

NewsItem _item({
  required String id,
  required String title,
  required String summary,
  required NewsCategory category,
  required String houseName,
  required String cityId,
  required String cityName,
  required DateTime publishedAt,
  required NewsSourceKind sourceKind,
  String? image,
  NewsIllustration illustration = NewsIllustration.category,
  String? sourceUrl,
  String gameType = GameTypes.escapeRoom,
  DateTime? startsAt,
  DateTime? endsAt,
  String? location,
  String? eventUrl,
}) {
  return NewsItem(
    id: id,
    title: title,
    summary: summary,
    category: category,
    houseName: houseName,
    houseId: _demoHouseId(cityId, houseName),
    cityId: cityId,
    cityName: cityName,
    image: image,
    illustration: illustration,
    publishedAt: publishedAt,
    sourceUrl: sourceUrl,
    sourceKind: sourceKind,
    gameType: gameType,
    startsAt: startsAt,
    endsAt: endsAt,
    location: location,
    eventUrl: eventUrl,
  );
}

/// Casa da notícia de demonstração. Sem par, o nome fica só texto.
String _demoHouseId(String cityId, String houseName) {
  return switch ((cityId, houseName)) {
    ('curitiba', 'Ninja Escape Room') => SampleIds.houseCwbRuaXv,
    ('curitiba', 'Minos Escape Room') => 'cwb-batel',
    ('curitiba', 'Puzzle Room Escape Game') => 'cwb-puzzle',
    ('arapoti', 'Synapse Escape Room') => 'arapoti-synapse',
    ('londrina', 'Fábrica Escape Room') => 'londrina-fabrica',
    ('florianopolis', 'Escape Master') => SampleIds.houseSpAugusta,
    ('santa-cruz-do-sul', 'Escape Master') => 'scs-master',
    ('santa-maria', 'Elementar Escape Room') => SampleIds.housePoaRedencao,
    ('brasilia-df', '60 Minutos Píer 21') => 'bsb-60-pier',
    ('ribeirao-preto-sp', '60 Minutos Santa Úrsula') => 'rp-60-ursula',
    _ => '',
  };
}
