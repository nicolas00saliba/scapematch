import 'package:scapematch/core/data/fake_database.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/features/catalog/domain/player_range.dart';
import 'package:scapematch/features/catalog/domain/room_category.dart';
import 'package:scapematch/features/catalog/domain/time_slot.dart';
import 'package:scapematch/features/catalog/presentation/room_labels.dart';
import 'package:scapematch/features/cities/domain/city.dart';
import 'package:scapematch/features/groups/domain/attendance.dart';
import 'package:scapematch/features/groups/domain/game_type.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/domain/group_rules.dart';
import 'package:scapematch/features/groups/domain/participant.dart';
import 'package:scapematch/features/social/data/sample_players.dart';

/// Casas e salas da demonstração: só parceiros reais.
///
/// Nome, cidade, endereço, texto, duração, faixa de jogadores e preço
/// vêm do site oficial quando ele publica o número. O que o site não
/// publica fica em [demoPriceCents] ou na faixa marcada no código como
/// demonstração. Horários da grade e grupos são de exemplo, para a
/// reserva simulada. Jogadores continuam fictícios.
const demoPriceCents = 10000;

String _asset(String house, String file) =>
    'assets/demo/parceiros/$house/$file';

String _vertical(String file) => 'assets/demo/parceiros/verticais/$file';

FakeDatabase buildSampleDatabase({required DateTime now}) {
  final schedule = _SampleSchedule(now);
  final curitiba = _city(SampleIds.curitiba, 'Curitiba', 'PR', 'Paraná');
  final saoPaulo = _city(SampleIds.saoPaulo, 'São Paulo', 'SP', 'São Paulo');
  final rio = _city(
    SampleIds.rioDeJaneiro,
    'Rio de Janeiro',
    'RJ',
    'Rio de Janeiro',
  );
  final beloHorizonte = _city(
    SampleIds.beloHorizonte,
    'Belo Horizonte',
    'MG',
    'Minas Gerais',
  );
  final portoAlegre = _city(
    SampleIds.portoAlegre,
    'Porto Alegre',
    'RS',
    'Rio Grande do Sul',
  );
  final arapoti = _city('arapoti', 'Arapoti', 'PR', 'Paraná');
  final londrina = _city('londrina', 'Londrina', 'PR', 'Paraná');
  final floripa = _city(
    'florianopolis',
    'Florianópolis',
    'SC',
    'Santa Catarina',
  );
  final santaCruz = _city(
    'santa-cruz-do-sul',
    'Santa Cruz do Sul',
    'RS',
    'Rio Grande do Sul',
  );
  final santaMaria = _city(
    'santa-maria',
    'Santa Maria',
    'RS',
    'Rio Grande do Sul',
  );
  final brasilia = _city('brasilia-df', 'Brasília', 'DF', 'Distrito Federal');
  final ribeirao = _city(
    'ribeirao-preto-sp',
    'Ribeirão Preto',
    'SP',
    'São Paulo',
  );

  final ninja = _house(
    SampleIds.houseCwbRuaXv,
    curitiba,
    'Ninja Escape Room',
    'Rebouças',
    'Rua 24 de Maio, 1025',
    -25.4456229,
    -49.2701361,
    logoAsset: _asset('ninja', 'logo.png'),
    coverImagePath: _cover('ninja'),
    website: 'https://ninjaescaperoom.com.br/',
  );
  final minos = _house(
    'cwb-batel',
    curitiba,
    'Minos Escape Room',
    'Centro',
    'Av. Sete de Setembro, 2131, sala 102',
    -25.4406100,
    -49.2746436,
    logoAsset: _asset('minos', 'logo.png'),
    coverImagePath: _cover('minos'),
    website: 'https://www.minosescaperoom.com.br/curitiba',
  );
  final puzzle = _house(
    'cwb-puzzle',
    curitiba,
    'Puzzle Room Escape Game',
    'Centro',
    'Rua Visconde de Nácar, 743',
    -25.4361328,
    -49.2749104,
    logoAsset: _asset('puzzle', 'logo.png'),
    logoOnDark: true,
    coverImagePath: _cover('puzzle'),
    website: 'https://www.puzzleroom.com.br/cenarios-curitiba/',
  );
  final synapse = _house(
    'arapoti-synapse',
    arapoti,
    'Synapse Escape Room',
    'Jardim Ceres',
    'Rua Dolores Barros Dias, 124',
    -24.1406502,
    -49.8320539,
    logoAsset: _asset('synapse', 'logo.png'),
    coverImagePath: _cover('synapse'),
    website: 'https://synapseescaperoom.com.br/room-lista.php',
  );
  final fabrica = _house(
    'londrina-fabrica',
    londrina,
    'Fábrica Escape Room',
    'Bandeirantes',
    'Rua Serra da Canastra, 657',
    -23.3012478,
    -51.2031618,
    logoAsset: _asset('fabrica', 'logo.png'),
    logoOnDark: true,
    coverImagePath: _cover('fabrica'),
    website: 'https://fabricaescape.com.br/',
  );
  final masterFloripa = _house(
    SampleIds.houseSpAugusta,
    floripa,
    'Escape Master',
    'Trindade',
    'Rua Lauro Linhares, 820',
    -27.5929897,
    -48.5213615,
    logoAsset: _asset('escapemaster', 'logo.png'),
    logoOnDark: true,
    coverImagePath: _cover('escapemaster'),
    website: 'https://escapemaster.com.br/',
  );
  final masterSantaCruz = _house(
    'scs-master',
    santaCruz,
    'Escape Master',
    'Monte Verde',
    'Rua Cedro, 319',
    -29.7299107,
    -52.4096451,
    logoAsset: _asset('escapemaster', 'logo.png'),
    logoOnDark: true,
    coverImagePath: _cover('escapemaster'),
    website: 'https://escapemaster.com.br/',
  );
  final elementar = _house(
    SampleIds.housePoaRedencao,
    santaMaria,
    'Elementar Escape Room',
    'Nossa Senhora de Lourdes',
    'Rua Antônio Loza, 46',
    -29.6958407,
    -53.8013234,
    logoAsset: _asset('elementar', 'logo.png'),
    logoOnDark: true,
    coverImagePath: _cover('elementar'),
    website: 'https://www.elementarescaperoom.com.br/',
  );
  final sessentaLogo = _asset('60minutos', 'logo.png');
  final sessentaCover = 'assets/images/venues/60minutos-cover.jpg';
  final pier = _house(
    'bsb-60-pier',
    brasilia,
    '60 Minutos Píer 21',
    'Asa Sul',
    'Shopping Pier 21, Piso L1, Loja P05',
    -15.81837,
    -47.87461,
    logoAsset: sessentaLogo,
    logoOnDark: true,
    coverImagePath: sessentaCover,
    website: 'https://www.60minutosescape.com/unidades/pier-21',
    receivesPayments: false,
    financeReady: false,
  );
  final park = _house(
    'bsb-60-park',
    brasilia,
    '60 Minutos ParkShopping',
    'Guará',
    'ParkShopping, 3º Piso',
    -15.83340,
    -47.95487,
    logoAsset: sessentaLogo,
    logoOnDark: true,
    coverImagePath: sessentaCover,
    website: 'https://www.60minutosescape.com/unidades/parkshopping',
    receivesPayments: false,
    financeReady: false,
  );
  final tagua = _house(
    'bsb-60-tagua',
    brasilia,
    '60 Minutos Taguatinga',
    'Taguatinga',
    'Taguatinga Shopping, 3º Piso, Loja 3036',
    -15.84145,
    -48.04401,
    logoAsset: sessentaLogo,
    logoOnDark: true,
    coverImagePath: sessentaCover,
    website: 'https://www.60minutosescape.com/unidades/taguatinga-shopping',
    receivesPayments: false,
    financeReady: false,
  );
  final ursula = _house(
    'rp-60-ursula',
    ribeirao,
    '60 Minutos Santa Úrsula',
    'Higienópolis',
    'Shopping Santa Úrsula, 2º Piso',
    -21.18246,
    -47.80819,
    logoAsset: sessentaLogo,
    logoOnDark: true,
    coverImagePath: sessentaCover,
    website: 'https://www.60minutosescape.com/unidades/santa-ursula',
    receivesPayments: false,
    financeReady: false,
  );

  final missao = _room(
    SampleIds.roomCwbCofre,
    ninja,
    'Missão Ninja',
    'Resgatar o elixir da sabedoria roubado do Imperador, num izakaya de Curitiba.',
    RoomCategory.adventure,
    8,
    60,
    Difficulty.medium,
    minimumPlayers: 2,
    photoAssets: [_vertical('ninja-missao-ninja-vertical.jpg')],
    verticalImagePath: _vertical('ninja-missao-ninja-vertical.jpg'),
  );
  final sayonara = _room(
    'room-cwb-lab',
    ninja,
    'Sayonara, Karen...',
    'Karen desapareceu. A porta do porão se fechou e o suspeito pode voltar.',
    RoomCategory.mystery,
    7,
    60,
    Difficulty.medium,
    minimumPlayers: 2,
    photoAssets: [_vertical('ninja-sayonara-karen-vertical.jpg')],
    verticalImagePath: _vertical('ninja-sayonara-karen-vertical.jpg'),
  );
  final yakuza = _room(
    SampleIds.roomCwbCaldeira,
    ninja,
    'Incriminados pela Yakuza',
    'Acusados num estúdio de tatuagem, é preciso provar a inocência.',
    RoomCategory.mystery,
    6,
    60,
    Difficulty.medium,
    minimumPlayers: 2,
    photoAssets: [_vertical('ninja-incriminados-pela-yakuza-vertical.jpg')],
    verticalImagePath: _vertical('ninja-incriminados-pela-yakuza-vertical.jpg'),
  );
  // A faixa de jogadores da Minos não está no site. 8 e 6 cabem nos grupos
  // de exemplo e ficam registrados como demonstração.
  final andy = _room(
    'room-cwb-opera',
    minos,
    'Viagem ao Quarto de Andy',
    'Um brinquedo de Andy foi parar na caixa de doações. O quarto precisa ser vasculhado.',
    RoomCategory.adventure,
    8,
    60,
    Difficulty.medium,
    minimumPlayers: 2,
    photoAssets: [_asset('minos', 'andy.jpg')],
    verticalImagePath: _vertical('minos-viagem-ao-quarto-de-andy-vertical.jpg'),
  );
  final billy = _room(
    'room-cwb-engrenagem',
    minos,
    'O Retorno de Billy',
    'Uma nova série dos jogos do sucessor de John Kramer coloca o grupo à prova.',
    RoomCategory.terror,
    6,
    60,
    Difficulty.medium,
    minimumPlayers: 2,
    photoAssets: [_asset('minos', 'billy.jpg')],
    verticalImagePath: _vertical('minos-o-retorno-de-billy-vertical.jpg'),
  );
  final freak = _room(
    'room-cwb-tumba',
    minos,
    'Freak Circus',
    'Um número de mágica acaba no Show dos Horrores.',
    RoomCategory.terror,
    6,
    60,
    Difficulty.medium,
    minimumPlayers: 2,
    photoAssets: [_asset('minos', 'freak.jpg')],
    verticalImagePath: _vertical('minos-freak-circus-vertical.jpg'),
  );
  final colecionador = _room(
    'room-cwb-colecionador',
    puzzle,
    'O Colecionador',
    'Presos na casa de Lindomar dos Anjos e da coleção de bonecas.',
    RoomCategory.terror,
    10,
    60,
    Difficulty.medium,
    minimumPlayers: 3,
    photoAssets: [_asset('puzzle', 'colecionador.jpg')],
    verticalImagePath: _vertical('puzzle-o-colecionador-vertical.jpg'),
  );
  final hacker = _room(
    'room-cwb-hacker',
    puzzle,
    'Hacker',
    'Parar o software de Kevin antes que ele ataque bancos e cartões.',
    RoomCategory.mystery,
    7,
    60,
    Difficulty.medium,
    minimumPlayers: 2,
    photoAssets: [_asset('puzzle', 'hacker.jpg')],
    verticalImagePath: _vertical('puzzle-hacker-vertical.jpg'),
  );
  final acerto = _room(
    'room-cwb-acerto',
    puzzle,
    'Acerto de Contas',
    'O Motoclube Larapius capturou quem tentou recuperar a moto de Trevas.',
    RoomCategory.mystery,
    10,
    60,
    Difficulty.medium,
    minimumPlayers: 4,
    photoAssets: [_asset('puzzle', 'acerto.jpg')],
    verticalImagePath: _vertical('puzzle-acerto-de-contas-vertical.jpg'),
  );
  final russia = _room(
    'room-cwb-russia',
    puzzle,
    'Operação Rússia',
    'Descobrir quem sumiu com o ex-agente da KGB Dimitri Ivanovich.',
    RoomCategory.mystery,
    8,
    60,
    Difficulty.medium,
    minimumPlayers: 2,
    photoAssets: [_asset('puzzle', 'operacao-russia.jpg')],
    verticalImagePath: _vertical('puzzle-operacao-russia-logo-vertical.jpg'),
  );
  final gama = _room(
    'room-apt-gama',
    synapse,
    'Gama Lab',
    'Achar o soro antes que o laboratório de Bruce Banner se destrua.',
    RoomCategory.scienceFiction,
    8,
    90,
    Difficulty.medium,
    minimumPlayers: 2,
    priceCents: 8000,
    photoAssets: [_asset('synapse', 'gama-lab.jpg')],
    verticalImagePath: _vertical('synapse-gama-lab-vertical.jpg'),
  );
  final matrix = _room(
    SampleIds.roomSpIzakaya,
    synapse,
    'M4tr1x',
    'Despertar de uma rotina que não é a vida real.',
    RoomCategory.scienceFiction,
    6,
    90,
    Difficulty.medium,
    minimumPlayers: 2,
    priceCents: 7000,
    photoAssets: [_asset('synapse', 'm4tr1x.jpg')],
    verticalImagePath: _vertical('synapse-m4tr1x-vertical.jpg'),
  );
  final teerrifier = _room(
    'room-apt-teerrifier',
    synapse,
    'Teerrifier',
    'Art está solto e caçando o grupo num lugar sombrio.',
    RoomCategory.terror,
    12,
    90,
    Difficulty.medium,
    minimumPlayers: 2,
    priceCents: 12000,
    photoAssets: [_asset('synapse', 'teerrifier.jpg')],
    verticalImagePath: _vertical('synapse-teerrifier-vertical.jpg'),
  );
  final sequestro = _room(
    'room-apt-sequestro',
    synapse,
    'Sequestro',
    'A unidade tática foi rendida antes de achar o sequestrador.',
    RoomCategory.mystery,
    4,
    90,
    Difficulty.medium,
    minimumPlayers: 2,
    priceCents: 10000,
    photoAssets: [_asset('synapse', 'sequestro.jpg')],
    verticalImagePath: _vertical('synapse-logo-vertical.jpg'),
  );
  final experimento = _room(
    'room-apt-experimento',
    synapse,
    'Experimento',
    'Descobrir o que o Dr. Thing fez antes que o laboratório seja incinerado.',
    RoomCategory.scienceFiction,
    6,
    90,
    Difficulty.medium,
    minimumPlayers: 2,
    photoAssets: [_asset('synapse', 'experimento.jpg')],
    verticalImagePath: _vertical('synapse-logo-vertical.jpg'),
  );
  final reliquias = _room(
    'room-apt-reliquias',
    synapse,
    'Box Relíquias do Infinito',
    'Encontrar as seis relíquias e selá-las no Relicário.',
    RoomCategory.adventure,
    6,
    90,
    Difficulty.medium,
    minimumPlayers: 2,
    photoAssets: [_asset('synapse', 'box-reliquias-do-infinito.jpg')],
    verticalImagePath: _vertical('synapse-logo-vertical.jpg'),
  );
  final vector = _room(
    'room-ldn-vector',
    fabrica,
    'Projeto Vector',
    'Infiltrar as instalações e descobrir por que o Dr. Dimitri adia o lançamento.',
    RoomCategory.scienceFiction,
    8,
    60,
    Difficulty.medium,
    minimumPlayers: 2,
    priceCents: 7500,
    photoAssets: [_asset('fabrica', 'projeto-vector.jpg')],
    verticalImagePath: _vertical('fabrica-projeto-vector-vertical.jpg'),
  );
  final sertao = _room(
    'room-ldn-sertao',
    fabrica,
    'Crime no Sertão',
    'Corrigir os erros do Delegado Raimundo e achar Xico, filho do prefeito.',
    RoomCategory.mystery,
    6,
    60,
    Difficulty.medium,
    minimumPlayers: 2,
    priceCents: 7500,
    photoAssets: [_asset('fabrica', 'crime-no-sertao.jpg')],
    verticalImagePath: _vertical('fabrica-crime-no-sertao-vertical.jpg'),
  );
  // A Escape Master não publica duração nem faixa. 60 min e estes tetos
  // são de demonstração. O Açougueiro está em breve e não entra.
  final volaris = _room(
    SampleIds.roomSpMetro,
    masterFloripa,
    'Operação Volaris',
    'Desvendar uma série de desaparecimentos. Dificuldade no site: 3,5/5.',
    RoomCategory.mystery,
    6,
    60,
    Difficulty.medium,
    minimumPlayers: 2,
    photoAssets: [_asset('escapemaster', 'volaris.jpg')],
    verticalImagePath: _vertical('escapemaster-operacao-volaris-vertical.jpg'),
  );
  final boateFloripa = _room(
    SampleIds.roomSpCobertura,
    masterFloripa,
    'Boate 319',
    'Detetives contratados para achar Polly. Dificuldade no site: 4/5.',
    RoomCategory.mystery,
    4,
    60,
    Difficulty.medium,
    minimumPlayers: 2,
    photoAssets: [_asset('escapemaster', 'boate-319.jpg')],
    verticalImagePath: _vertical('escapemaster-boate-319-vertical.jpg'),
  );
  final volarisSul = _room(
    'room-scs-volaris',
    masterSantaCruz,
    'Operação Volaris',
    'Desvendar uma série de desaparecimentos. Dificuldade no site: 3,5/5.',
    RoomCategory.mystery,
    6,
    60,
    Difficulty.medium,
    minimumPlayers: 2,
    photoAssets: [_asset('escapemaster', 'volaris.jpg')],
    verticalImagePath: _vertical('escapemaster-operacao-volaris-vertical.jpg'),
  );
  final boateSul = _room(
    'room-scs-boate',
    masterSantaCruz,
    'Boate 319',
    'Detetives contratados para achar Polly. Dificuldade no site: 4/5.',
    RoomCategory.mystery,
    6,
    60,
    Difficulty.medium,
    minimumPlayers: 2,
    photoAssets: [_asset('escapemaster', 'boate-319.jpg')],
    verticalImagePath: _vertical('escapemaster-boate-319-vertical.jpg'),
  );
  final arquivado = _room(
    SampleIds.roomPoaEstufa,
    elementar,
    'Projeto Arquivado',
    'Uma das duas salas da Elementar Escape Room, em Santa Maria.',
    RoomCategory.mystery,
    6,
    60,
    Difficulty.medium,
    minimumPlayers: 2,
    priceCents: 7800,
    photoAssets: [_asset('elementar', 'projeto-arquivado.jpg')],
    verticalImagePath: _vertical('elementar-projeto-arquivado-vertical.jpg'),
  );
  final selecao = _room(
    'room-sm-selecao',
    elementar,
    'A Seleção',
    'Uma das duas salas da Elementar Escape Room, em Santa Maria.',
    RoomCategory.mystery,
    5,
    60,
    Difficulty.medium,
    minimumPlayers: 2,
    priceCents: 7800,
    photoAssets: [_asset('elementar', 'a-selecao.jpg')],
    verticalImagePath: _vertical('elementar-a-selecao-vertical.jpg'),
  );

  final slotMissaoSoon = schedule.soonSlot('slot-cwb-cofre-sat', missao.id);
  final slotMissaoFree = schedule.free('slot-cwb-cofre-sun', missao.id, 0);
  final slotMissaoMissed = schedule.at(
    'slot-cwb-cofre-missed',
    missao.id,
    schedule.yesterdayAt(14, 0),
  );
  final slotSayonaraFree = schedule.free('slot-cwb-lab-sat', sayonara.id, 0);
  final slotSayonaraQuase = schedule.spreadSlot(
    'slot-cwb-lab-quase',
    sayonara.id,
    2,
  );
  final slotSotao = schedule.spreadSlot('slot-cwb-sotao-quase', sayonara.id, 3);
  final slotPorao = schedule.spreadSlot('slot-cwb-porao-quase', yakuza.id, 7);
  final slotYakuzaFree = schedule.free('slot-cwb-caldeira-free', yakuza.id, 3);
  final slotYakuzaFechado = schedule.at(
    'slot-cwb-xv-fechado',
    missao.id,
    schedule.yesterdayEvening,
  );
  final slotNave = schedule.spreadSlot('slot-cwb-nave-quase', sayonara.id, 4);
  final slotAndyFree = schedule.free('slot-cwb-opera-fri', andy.id, 0);
  final slotAndyLater = schedule.laterSlot('slot-cwb-opera-sat', andy.id);
  final slotTrilha = schedule.spreadSlot('slot-cwb-trilha-quase', andy.id, 5);
  final slotBillyFree = schedule.free('slot-cwb-engrenagem-free', billy.id, 2);
  final slotBillyQuase = schedule.spreadSlot(
    'slot-cwb-engrenagem-quase',
    billy.id,
    1,
  );
  final slotFreakFree = schedule.free('slot-cwb-tumba-free', freak.id, 2);
  final slotFreakQuase = schedule.spreadSlot(
    'slot-cwb-tumba-quase',
    freak.id,
    0,
  );
  final slotSatelite = schedule.spreadSlot(
    'slot-cwb-satelite-quase',
    freak.id,
    6,
  );
  final slotColecionadorA = schedule.openingSlot(
    'slot-cwb-near-0',
    colecionador.id,
    0,
  );
  final slotColecionadorB = schedule.openingSlot(
    'slot-cwb-near-1',
    colecionador.id,
    9,
  );
  final slotHackerA = schedule.openingSlot('slot-cwb-near-2', hacker.id, 2);
  final slotHackerB = schedule.openingSlot('slot-cwb-near-4', hacker.id, 10);
  final slotAcerto = schedule.openingSlot('slot-cwb-near-3', acerto.id, 3);
  final slotRussia = schedule.free('slot-cwb-russia', russia.id, 4);
  final slotGama = schedule.openingSlot('slot-apt-gama', gama.id, 12);
  final slotMatrix = schedule.free('slot-sp-izakaya-sat', matrix.id, 0);
  final slotMatrixSun = schedule.free('slot-sp-izakaya-sun', matrix.id, 1);
  final slotMatrixOverlap = schedule.at(
    SampleIds.slotSpIzakayaOverlap,
    boateFloripa.id,
    schedule.soonAt.add(const Duration(minutes: 10)),
  );
  final slotTeer = schedule.free('slot-apt-teerrifier', teerrifier.id, 2);
  final slotSequestro = schedule.free('slot-apt-sequestro', sequestro.id, 3);
  final slotExperimento = schedule.free(
    'slot-apt-experimento',
    experimento.id,
    4,
  );
  final slotReliquias = schedule.free('slot-apt-reliquias', reliquias.id, 5);
  final slotVector = schedule.free('slot-ldn-vector', vector.id, 1);
  final slotSertao = schedule.free('slot-ldn-sertao', sertao.id, 2);
  final slotVolarisSoon = schedule.soonSlot('slot-sp-metro-sat', volaris.id);
  final slotVolarisFree = schedule.free(
    SampleIds.slotSpMetroSun,
    volaris.id,
    0,
  );
  final slotBoate = schedule.laterSlot(
    SampleIds.slotSpCoberturaFri,
    boateFloripa.id,
  );
  final slotVolarisSul = schedule.free('slot-scs-volaris', volarisSul.id, 1);
  final slotBoateSul = schedule.free('slot-scs-boate', boateSul.id, 2);
  final slotArquivadoSoon = schedule.soonSlot(
    'slot-poa-estufa-fri',
    arquivado.id,
  );
  final slotArquivadoSat = schedule.free(
    'slot-poa-estufa-sat',
    arquivado.id,
    0,
  );
  final slotArquivadoFree = schedule.free(
    SampleIds.slotPoaEstufaFree,
    arquivado.id,
    1,
  );
  final slotSelecao = schedule.free('slot-sm-selecao', selecao.id, 3);

  final groups = [
    // A sessão usa a faixa da sala (2–8 no site). Sete sentados e uma
    // vaga: o cartão continua quase cheio, sem mínimo igual ao máximo.
    _group(
      now: now,
      id: SampleIds.groupCwbCofreAlmost,
      city: curitiba,
      house: ninja,
      room: missao,
      slot: slotMissaoSoon,
      totalSpots: 8,
      names: ['Marina', 'Caio', 'Helena', 'Davi', 'Léo', 'Bia', 'Duda'],
    ),
    _group(
      now: now,
      id: 'grp-cwb-opera-open',
      city: curitiba,
      house: minos,
      room: andy,
      slot: slotAndyLater,
      totalSpots: 8,
      names: ['Caê', 'Vera', 'Nuno'],
    ),
    _group(
      now: now,
      id: 'grp-cwb-lab-quase',
      city: curitiba,
      house: ninja,
      room: sayonara,
      slot: slotSayonaraQuase,
      totalSpots: 5,
      names: ['Ana', 'Bia', 'Caio', 'Duda'],
    ),
    _group(
      now: now,
      id: 'grp-cwb-sotao-quase',
      city: curitiba,
      house: ninja,
      room: sayonara,
      slot: slotSotao,
      totalSpots: 5,
      names: ['Eva', 'Fábio', 'Gabi'],
      minimumSpots: 5,
    ),
    _group(
      now: now,
      id: 'grp-cwb-nave-quase',
      city: curitiba,
      house: ninja,
      room: sayonara,
      slot: slotNave,
      totalSpots: 6,
      names: ['Hugo', 'Iara', 'Júlio', 'Kai', 'Lara'],
    ),
    _group(
      now: now,
      id: 'grp-cwb-engrenagem-quase',
      city: curitiba,
      house: minos,
      room: billy,
      slot: slotBillyQuase,
      totalSpots: 6,
      names: ['Milo', 'Nina', 'Otto', 'Pietra'],
    ),
    _group(
      now: now,
      id: 'grp-cwb-tumba-quase',
      city: curitiba,
      house: minos,
      room: freak,
      slot: slotFreakQuase,
      totalSpots: 6,
      names: ['Quim', 'Rita', 'Sara', 'Téo', 'Uma'],
    ),
    _group(
      now: now,
      id: 'grp-cwb-trilha-quase',
      city: curitiba,
      house: minos,
      room: andy,
      slot: slotTrilha,
      totalSpots: 6,
      names: ['Vini', 'Wanda', 'Xande', 'Yara'],
    ),
    _group(
      now: now,
      id: 'grp-cwb-porao-quase',
      city: curitiba,
      house: ninja,
      room: yakuza,
      slot: slotPorao,
      totalSpots: 5,
      names: ['Zeca', 'Aline', 'Bruno', 'Cris'],
      minimumSpots: 5,
    ),
    _group(
      now: now,
      id: 'grp-cwb-satelite-quase',
      city: curitiba,
      house: minos,
      room: freak,
      slot: slotSatelite,
      totalSpots: 6,
      names: ['Dani', 'Elio', 'Fran', 'Guto', 'Hélio'],
    ),
    _group(
      now: now,
      id: SampleIds.groupSpMetroAlmost,
      city: floripa,
      house: masterFloripa,
      room: volaris,
      slot: slotVolarisSoon,
      totalSpots: 6,
      names: ['Lia', 'Miguel', 'Tainá', 'Rafa', 'João'],
    ),
    _group(
      now: now,
      id: SampleIds.groupSpCoberturaOpen,
      city: floripa,
      house: masterFloripa,
      room: boateFloripa,
      slot: slotBoate,
      totalSpots: 4,
      names: ['Paula'],
      minimumSpots: 4,
    ),
    _group(
      now: now,
      id: 'grp-poa-estufa-almost',
      city: santaMaria,
      house: elementar,
      room: arquivado,
      slot: slotArquivadoSoon,
      totalSpots: 4,
      names: ['Téo', 'Valentina', 'Will'],
    ),
    _group(
      now: now,
      id: 'grp-cwb-cofre-missed',
      city: curitiba,
      house: ninja,
      room: missao,
      slot: slotMissaoMissed,
      totalSpots: 6,
      names: ['Paula', 'Rui'],
      minimumSpots: 6,
      closesAt: now.subtract(const Duration(hours: 26)),
      cancelledAt: now.subtract(const Duration(hours: 20)),
      cancelReason: 'O grupo não confirmou a tempo',
    ),
    _group(
      now: now,
      id: SampleIds.groupCwbClosed,
      city: curitiba,
      house: ninja,
      room: missao,
      slot: slotYakuzaFechado,
      totalSpots: 4,
      names: ['Olga', 'Paulo', 'Rita', 'Nícolas'],
      localUserId: 'user-local',
      minimumSpots: 2,
    ),
    _group(
      now: now,
      id: 'grp-curitiba-near-0',
      city: curitiba,
      house: puzzle,
      room: colecionador,
      slot: slotColecionadorA,
      totalSpots: 9,
      names: ['Ana', 'Beto', 'Cris', 'Duda', 'Eva'],
      minimumSpots: 9,
    ),
    _group(
      now: now,
      id: 'grp-curitiba-near-1',
      city: curitiba,
      house: puzzle,
      room: colecionador,
      slot: slotColecionadorB,
      totalSpots: 8,
      names: ['Lia'],
      minimumSpots: 8,
    ),
    _group(
      now: now,
      id: 'grp-curitiba-near-2',
      city: curitiba,
      house: puzzle,
      room: hacker,
      slot: slotHackerA,
      totalSpots: 4,
      names: ['Otto', 'Nara', 'Caio'],
      minimumSpots: 4,
    ),
    _group(
      now: now,
      id: 'grp-curitiba-near-3',
      city: curitiba,
      house: puzzle,
      room: acerto,
      slot: slotAcerto,
      totalSpots: 10,
      names: ['Ivo', 'Bia', 'Davi', 'Fran', 'Guto', 'Hugo', 'Iara', 'João'],
      minimumSpots: 10,
    ),
    _group(
      now: now,
      id: 'grp-curitiba-near-4',
      city: curitiba,
      house: puzzle,
      room: hacker,
      slot: slotHackerB,
      totalSpots: 5,
      names: ['Kai', 'Léo'],
      minimumSpots: 5,
    ),
    _group(
      now: now,
      id: 'grp-arapoti-gama',
      city: arapoti,
      house: synapse,
      room: gama,
      slot: slotGama,
      totalSpots: 6,
      names: ['Mia', 'Nuno'],
      minimumSpots: 6,
    ),
    _group(
      now: now,
      id: 'grp-ldn-vector',
      city: londrina,
      house: fabrica,
      room: vector,
      slot: slotVector,
      totalSpots: 6,
      names: ['Olga', 'Paulo', 'Rita', 'Nícolas'],
      minimumSpots: 6,
    ),
  ];

  return FakeDatabase(
    cities: [
      curitiba,
      arapoti,
      londrina,
      floripa,
      santaCruz,
      santaMaria,
      saoPaulo,
      rio,
      beloHorizonte,
      portoAlegre,
      brasilia,
      ribeirao,
    ],
    houses: [
      ninja,
      minos,
      puzzle,
      synapse,
      fabrica,
      masterFloripa,
      masterSantaCruz,
      elementar,
      pier,
      park,
      tagua,
      ursula,
    ],
    rooms: [
      missao,
      sayonara,
      yakuza,
      andy,
      billy,
      freak,
      colecionador,
      hacker,
      acerto,
      russia,
      gama,
      matrix,
      teerrifier,
      sequestro,
      experimento,
      reliquias,
      vector,
      sertao,
      volaris,
      boateFloripa,
      volarisSul,
      boateSul,
      arquivado,
      selecao,
      ..._sixtyRooms(pier, park, tagua, ursula),
    ],
    slots: _padRoomSlots(schedule, [
      slotMissaoSoon,
      slotMissaoFree,
      slotMissaoMissed,
      slotSayonaraFree,
      slotSayonaraQuase,
      slotSotao,
      slotPorao,
      slotYakuzaFree,
      slotYakuzaFechado,
      slotNave,
      slotAndyFree,
      slotAndyLater,
      slotTrilha,
      slotBillyFree,
      slotBillyQuase,
      slotFreakFree,
      slotFreakQuase,
      slotSatelite,
      slotColecionadorA,
      slotColecionadorB,
      slotHackerA,
      slotHackerB,
      slotAcerto,
      slotRussia,
      slotGama,
      slotMatrix,
      slotMatrixSun,
      slotMatrixOverlap,
      slotTeer,
      slotSequestro,
      slotExperimento,
      slotReliquias,
      slotVector,
      slotSertao,
      slotVolarisSoon,
      slotVolarisFree,
      slotBoate,
      slotVolarisSul,
      slotBoateSul,
      slotArquivadoSoon,
      slotArquivadoSat,
      slotArquivadoFree,
      slotSelecao,
    ]),
    groups: groups,
  );
}

City _city(String id, String name, String stateCode, String stateName) {
  return City(id: id, name: name, stateCode: stateCode, stateName: stateName);
}

/// [website] é a página oficial da casa. Só a demonstração preenche: a
/// vitrine do banco não tem essa coluna.
EscapeHouse _house(
  String id,
  City city,
  String name,
  String neighborhood,
  String streetAddress,
  double latitude,
  double longitude, {
  String logoAsset = '',
  bool logoOnDark = false,
  String website = '',
  String coverImagePath = '',
  bool receivesPayments = true,
  bool financeReady = true,
}) {
  return EscapeHouse(
    id: id,
    cityId: city.id,
    name: name,
    neighborhood: neighborhood,
    streetAddress: streetAddress,
    latitude: latitude,
    longitude: longitude,
    logoAsset: logoAsset,
    logoOnDark: logoOnDark,
    website: website,
    coverImagePath: coverImagePath,
    receivesPayments: receivesPayments,
    financeReady: financeReady,
  );
}

String _cover(String house) => 'assets/images/venues/$house-cover.jpg';

String _sixtyPoster(String slug) =>
    'assets/demo/parceiros/verticais/60minutos-$slug-vertical.jpg';

/// Salas oficiais da 60 Minutos. Faixa de jogadores da página da unidade.
List<EscapeRoom> _sixtyRooms(
  EscapeHouse pier,
  EscapeHouse park,
  EscapeHouse tagua,
  EscapeHouse ursula,
) {
  EscapeRoom room(
    String id,
    EscapeHouse house,
    String name,
    String theme,
    RoomCategory category,
    int capacity,
    int minimum,
    Difficulty difficulty,
    String slug,
  ) {
    final poster = _sixtyPoster(slug);
    return _room(
      id,
      house,
      name,
      theme,
      category,
      capacity,
      60,
      difficulty,
      minimumPlayers: minimum,
      priceCents: 8490,
      photoAssets: [poster],
      verticalImagePath: poster,
      cancelWindow: const Duration(hours: 6),
    );
  }

  return [
    room('room-60-pier-graal', pier, 'A Busca pelo Santo Graal', 'O início da maldição.', RoomCategory.adventure, 8, 4, Difficulty.medium, 'santo-graal'),
    room('room-60-pier-hora', pier, 'Operação Hora Zero', 'O inimigo tem muitas faces.', RoomCategory.mystery, 8, 4, Difficulty.medium, 'hora-zero'),
    room('room-60-pier-k13', pier, 'Pandemia K-13', 'O mundo precisa de um herói.', RoomCategory.scienceFiction, 8, 3, Difficulty.hard, 'pandemia-k13'),
    room('room-60-pier-chronnos', pier, 'Projeto Chronnos', 'Um novo paradoxo temporal. Dois caminhos na mesma sala.', RoomCategory.scienceFiction, 6, 3, Difficulty.hard, 'projeto-chronnos'),
    room('room-60-pier-will', pier, 'A Casa do Will', 'A busca pelo garoto desaparecido.', RoomCategory.mystery, 6, 3, Difficulty.medium, 'casa-do-will'),
    room('room-60-pier-devorador', pier, 'O Devorador de Mentes', 'A ameaça do Mind Flayer.', RoomCategory.mystery, 8, 3, Difficulty.hard, 'devorador-mentes'),
    room('room-60-pier-cativeiro', pier, 'Cativeiro', 'O Esfolador de Santa Bárbara. 12 anos.', RoomCategory.mystery, 8, 4, Difficulty.hard, 'cativeiro'),
    room('room-60-park-ilha', park, 'Ilha dos Piratas', 'O tesouro de Gol D. Roger.', RoomCategory.adventure, 6, 3, Difficulty.medium, 'ilha-dos-piratas'),
    room('room-60-park-orbe', park, 'A Profecia do Orbe Mágico', 'Desvende o segredo do Ministério da Magia.', RoomCategory.adventure, 8, 4, Difficulty.medium, 'orbe-magico'),
    room('room-60-park-anel', park, 'O Anel do Poder', 'O Mago Cinzento os convoca.', RoomCategory.adventure, 8, 4, Difficulty.hard, 'anel-do-poder'),
    room('room-60-park-wars', park, 'Scape Wars', 'O resgate da lendária Millenium.', RoomCategory.scienceFiction, 8, 4, Difficulty.medium, 'scape-wars'),
    room('room-60-park-matadouro', park, 'Matadouro', 'Ele sempre esteve observando. 12 anos.', RoomCategory.mystery, 8, 4, Difficulty.hard, 'matadouro'),
    room('room-60-park-fnaf', park, 'FNAF', 'Última noite com Freddy. 12 anos.', RoomCategory.mystery, 6, 3, Difficulty.hard, 'fnaf'),
    room('room-60-park-zumbi', park, 'A Ameaça Zumbi', 'O perigo está em todo lugar. 12 anos.', RoomCategory.mystery, 10, 4, Difficulty.hard, 'ameaca-zumbi'),
    room('room-60-tagua-museu', tagua, 'Museu dos Mistérios', 'Tudo por um biscoito.', RoomCategory.mystery, 6, 2, Difficulty.medium, 'museu-misterios'),
    room('room-60-tagua-story', tagua, 'Escape Story', 'Resgate ao Xerife.', RoomCategory.adventure, 6, 2, Difficulty.medium, 'escape-story'),
    room('room-60-ursula-ilha', ursula, 'Ilha dos Piratas', 'O tesouro de Gol D. Roger.', RoomCategory.adventure, 10, 4, Difficulty.medium, 'ilha-dos-piratas'),
    room('room-60-ursula-orbe', ursula, 'A Profecia do Orbe Mágico', 'Desvende o segredo do Ministério da Magia.', RoomCategory.adventure, 8, 4, Difficulty.medium, 'orbe-magico'),
    room('room-60-ursula-graal', ursula, 'A Busca pelo Santo Graal', 'O início da maldição.', RoomCategory.adventure, 8, 4, Difficulty.medium, 'santo-graal'),
    room('room-60-ursula-hora', ursula, 'Operação Hora Zero', 'O inimigo tem muitas faces.', RoomCategory.mystery, 8, 3, Difficulty.medium, 'hora-zero'),
    room('room-60-ursula-cativeiro', ursula, 'Cativeiro', 'O Esfolador de Santa Bárbara. 12 anos.', RoomCategory.mystery, 8, 4, Difficulty.hard, 'cativeiro'),
    room('room-60-ursula-fnaf', ursula, 'FNAF', 'Última noite com Freddy. 12 anos.', RoomCategory.mystery, 8, 3, Difficulty.hard, 'fnaf'),
  ];
}

EscapeRoom _room(
  String id,
  EscapeHouse house,
  String name,
  String theme,
  RoomCategory category,
  int capacity,
  int durationMinutes,
  Difficulty difficulty, {
  String gameType = GameTypes.escapeRoom,
  int? minimumPlayers,
  int? priceCents,
  List<String> photoAssets = const [],
  String verticalImagePath = '',
  Duration cancelWindow = const Duration(hours: 2),
}) {
  final minimum = minimumPlayers ?? suggestedRoomMinimum(capacity);
  assert(minimum >= 2 && minimum <= 6 && minimum <= capacity, id);
  return EscapeRoom(
    id: id,
    houseId: house.id,
    name: name,
    theme: theme,
    category: category,
    capacity: capacity,
    durationMinutes: durationMinutes,
    difficulty: difficulty,
    priceCents: priceCents ?? demoPriceCents,
    gameType: gameType,
    minimumPlayers: minimum,
    cancelWindow: cancelWindow,
    photoAssets: photoAssets,
    verticalImagePath: verticalImagePath,
    logoAsset: house.logoAsset,
    logoOnDark: house.logoOnDark,
    rating: demoRoomRating(id),
  );
}

/// Nota de exemplo, estável por sala. A vitrine real lê o agregado do banco.
RoomRating demoRoomRating(String id) {
  var hash = 0;
  for (final unit in id.codeUnits) {
    hash = (hash * 33 + unit) & 0x7fffffff;
  }
  final halves = 7 + (hash % 4);
  return RoomRating(average: halves / 2, count: 6 + (hash % 29));
}

class _SampleSchedule {
  _SampleSchedule(this.now);

  final DateTime now;

  /// 14:00, 16:30, 19:00 e 21:00. Fora disso a grade não marca sessão.
  static const _openings = <(int, int)>[(14, 0), (16, 30), (19, 0), (21, 0)];

  /// A sessão de exemplo que ainda está na janela de 2 h.
  ///
  /// Se couber um horário da casa nessa janela, ele entra. Senão, fica
  /// 1 h 30 min à frente, no :00 ou :30, para o teste da janela continuar
  /// com uma única sessão por cidade.
  DateTime get soonAt {
    // Sempre 14:00, 16:30, 19:00 ou 21:00, e mais de 1 h à frente.
    // No instante exato (13:00 para a sessão das 14:00) o prazo curto
    // já passou e o grupo nasceria cancelado, sumindo das listas.
    final earliest = now.add(const Duration(hours: 1));
    for (final candidate in _walk(after: earliest)) {
      return candidate;
    }
    return earliest.add(const Duration(minutes: 1));
  }

  /// Alguns dias à frente, de noite, fora da janela de 2 h.
  DateTime get laterAt {
    final day = now.add(const Duration(days: 4));
    return DateTime(day.year, day.month, day.day, 21, 0);
  }

  /// Ontem às 19:00. A casa já pode marcar falta nessa sessão.
  DateTime get yesterdayEvening => yesterdayAt(19, 0);

  /// Um horário da casa no dia anterior.
  DateTime yesterdayAt(int hour, int minute) {
    final day = now.subtract(const Duration(days: 1));
    return DateTime(day.year, day.month, day.day, hour, minute);
  }

  DateTime get past {
    var day = DateTime(now.year, now.month, now.day);
    for (var i = 0; i < 4; i++) {
      for (final (hour, minute) in _openings.reversed) {
        final candidate = DateTime(day.year, day.month, day.day, hour, minute);
        if (candidate.isBefore(now)) {
          return candidate;
        }
      }
      day = day.subtract(const Duration(days: 1));
    }
    return now.subtract(const Duration(hours: 3));
  }

  /// O [index]-ésimo horário da casa depois da sessão curta, com pelo
  /// menos 2 h de folga para não virar uma segunda sessão “dentro da janela”.
  DateTime opening(int index) {
    final afterSoon = soonAt.add(const Duration(minutes: 100));
    final afterWindow = now.add(const Duration(hours: 2));
    final after = afterSoon.isAfter(afterWindow) ? afterSoon : afterWindow;
    return _walk(after: after.subtract(const Duration(minutes: 1)))
        .elementAt(index);
  }

  DateTime freeAt(int index) {
    final after = now.add(const Duration(hours: 26));
    return _walk(after: after.subtract(const Duration(minutes: 1)))
        .elementAt(index);
  }

  TimeSlot soonSlot(String id, String roomId) => _take(id, roomId, soonAt);

  TimeSlot openingSlot(String id, String roomId, int index) =>
      _take(id, roomId, opening(index));

  TimeSlot laterSlot(String id, String roomId) => _take(id, roomId, laterAt);

  /// Espalha os grupos extras na semana, com mais movimento na sexta e no sábado.
  DateTime spread(int index) {
    const plan = <(int, int, int)>[
      (DateTime.wednesday, 16, 30),
      (DateTime.thursday, 14, 0),
      (DateTime.friday, 16, 30),
      (DateTime.friday, 19, 0),
      (DateTime.friday, 21, 0),
      (DateTime.saturday, 14, 0),
      (DateTime.saturday, 16, 30),
      (DateTime.saturday, 19, 0),
      (DateTime.saturday, 21, 0),
      (DateTime.sunday, 16, 30),
    ];
    final spec = plan[index % plan.length];
    var day = DateTime(now.year, now.month, now.day);
    while (day.weekday != spec.$1) {
      day = day.add(const Duration(days: 1));
    }
    var candidate = DateTime(day.year, day.month, day.day, spec.$2, spec.$3);
    final soonEnd = soonAt.add(const Duration(minutes: 100));
    while (!candidate.isAfter(now.add(const Duration(hours: 1))) ||
        (candidate.isBefore(soonEnd) &&
            soonAt.isBefore(candidate.add(const Duration(minutes: 100))))) {
      candidate = candidate.add(const Duration(days: 7));
    }
    return candidate;
  }

  TimeSlot spreadSlot(String id, String roomId, int index) {
    return _take(id, roomId, spread(index));
  }

  TimeSlot free(String id, String roomId, int index) {
    return _take(id, roomId, freeAt(index));
  }

  TimeSlot at(String id, String roomId, DateTime startsAt) {
    return _take(id, roomId, _minute(startsAt));
  }

  Iterable<DateTime> _walk({required DateTime after}) sync* {
    var day = DateTime(after.year, after.month, after.day);
    for (var i = 0; i < 40; i++) {
      for (final (hour, minute) in _openings) {
        final candidate = DateTime(day.year, day.month, day.day, hour, minute);
        if (candidate.isAfter(after)) {
          yield candidate;
        }
      }
      day = day.add(const Duration(days: 1));
    }
  }

  TimeSlot _take(String id, String roomId, DateTime startsAt) {
    return TimeSlot(id: id, roomId: roomId, startsAt: startsAt);
  }
}

DateTime _minute(DateTime value) {
  return DateTime(value.year, value.month, value.day, value.hour, value.minute);
}

List<TimeSlot> _padRoomSlots(_SampleSchedule schedule, List<TimeSlot> slots) {
  final byRoom = <String, List<TimeSlot>>{};
  for (final slot in slots) {
    byRoom.putIfAbsent(slot.roomId, () => []).add(slot);
  }
  final padded = [...slots];
  for (final entry in byRoom.entries) {
    final used = entry.value.map((slot) => slot.startsAt).toSet();
    final roomId = entry.key;
    if (used.add(schedule.past)) {
      padded.add(
        TimeSlot(id: '$roomId-past', roomId: roomId, startsAt: schedule.past),
      );
    }
    var added = 0;
    var index = 0;
    while (added < 3 && index < 24) {
      final startsAt = schedule.freeAt(index);
      index += 1;
      if (!startsAt.isAfter(schedule.now) || !used.add(startsAt)) {
        continue;
      }
      padded.add(
        TimeSlot(
          id: '$roomId-extra-$index',
          roomId: roomId,
          startsAt: startsAt,
        ),
      );
      added += 1;
    }
  }
  return padded;
}

Group _group({
  required String id,
  required City city,
  required EscapeHouse house,
  required EscapeRoom room,
  required TimeSlot slot,
  required int totalSpots,
  required List<String> names,
  String note = '',
  String gameType = GameTypes.escapeRoom,
  String? roomName,
  String? localUserId,
  int? minimumSpots,
  DateTime? closesAt,
  DateTime? cancelledAt,
  String cancelReason = '',
  required DateTime now,
}) {
  assert(house.cityId == city.id, id);
  assert(room.houseId == house.id, id);
  assert(slot.roomId == room.id, id);
  final minimum = minimumSpots ?? room.minimumPlayers;
  assert(names.isNotEmpty, id);
  assert(names.length <= totalSpots, id);
  assert(totalSpots <= room.capacity, id);
  assert(minimum >= room.minimumPlayers && minimum <= room.capacity, id);
  assert(totalSpots >= minimum, id);
  return Group(
    id: id,
    cityId: city.id,
    cityName: city.name,
    houseId: house.id,
    houseName: house.name,
    neighborhood: house.neighborhood,
    roomId: room.id,
    roomName: roomName ?? room.name,
    roomTheme: room.theme,
    roomCapacity: room.capacity,
    roomMinimum: room.minimumPlayers,
    durationMinutes: room.durationMinutes,
    difficulty: room.difficulty,
    slotId: slot.id,
    startsAt: slot.startsAt,
    cancelledAt: cancelledAt,
    filledSpots: names.length,
    totalSpots: totalSpots,
    priceCents: room.priceCents,
    gameType: gameType,
    note: note,
    minimumSpots: minimum,
    confirmedAt: cancelledAt == null && names.length >= minimum ? now : null,
    closesAt:
        closesAt ?? GroupRules.closeDeadline(startsAt: slot.startsAt, now: now),
    cancelReason: cancelReason,
    cancelWindow: room.cancelWindow,
    streetAddress: house.streetAddress,
    coverAsset: roomLandscapeAsset(roomCoverAsset(room)),
    photoAssets: room.photoAssets,
    photoUrls: room.photoUrls,
    photoPaths: room.photoPaths,
    verticalImagePath: room.verticalImagePath,
    verticalImageUrl: room.verticalImageUrl,
    participants: [
      for (var index = 0; index < names.length; index++)
        Participant(
          id: '$id-p$index',
          userId: localUserId != null && index == names.length - 1
              ? localUserId
              : samplePlayerUserIds[names[index]],
          displayName: names[index],
          isCreator: index == 0,
          isLocalUser: localUserId != null && index == names.length - 1,
          attendance: cancelledAt != null
              ? AttendanceStatus.cancelled
              : index == 0
              ? AttendanceStatus.confirmed
              : AttendanceStatus.joined,
          payment: cancelledAt != null
              ? PaymentStatus.released
              : names.length >= minimum
              ? PaymentStatus.paid
              : PaymentStatus.reserved,
          refundReason: cancelledAt != null
              ? RefundReason.groupDidNotClose
              : RefundReason.none,
        ),
    ],
  );
}
