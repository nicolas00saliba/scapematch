do $$
declare
  v_ninja uuid;
  v_puzzle uuid;
  v_minos uuid;
  v_synapse uuid;
  v_fabrica uuid;
  v_floripa uuid;
  v_sul uuid;
  v_elementar uuid;
begin
  v_ninja := private.ensure_partner_venue(
    'Ninja Escape Room', 'curitiba', 'Rebouças', 'Rua 24 de Maio', '1025',
    'assets/demo/parceiros/ninja/logo.png', false, 'approved'
  );
  v_puzzle := private.ensure_partner_venue(
    'Puzzle Room Escape Game', 'curitiba', 'Centro', 'Rua Visconde de Nácar', '743',
    'assets/demo/parceiros/puzzle/logo.png', true, 'approved'
  );
  v_minos := private.ensure_partner_venue(
    'Minos Escape Room', 'curitiba', 'Centro', 'Av. Sete de Setembro', '2131',
    'assets/demo/parceiros/minos/logo.png', false, 'approved'
  );
  v_synapse := private.ensure_partner_venue(
    'Synapse Escape Room', 'arapoti-pr', 'Jardim Ceres', 'Rua Dolores Barros Dias', '124',
    'assets/demo/parceiros/synapse/logo.png', false, 'approved'
  );
  update public.venues
  set
    is_partner = true,
    logo_asset = case
      when logo_asset = '' then 'assets/demo/parceiros/fabrica/logo.png'
      else logo_asset
    end,
    logo_on_dark = case
      when logo_asset = '' then true
      else logo_on_dark
    end
  where id = '7645d3d3-a53b-4564-b044-404f114d19b6';
  if found then
    v_fabrica := '7645d3d3-a53b-4564-b044-404f114d19b6';
  else
    v_fabrica := private.ensure_partner_venue(
      'Fábrica Escape Room', 'londrina-pr', 'Bandeirantes',
      'Rua Serra da Canastra', '657',
      'assets/demo/parceiros/fabrica/logo.png', true, 'approved'
    );
  end if;
  v_floripa := private.ensure_partner_venue(
    'Escape Master', 'florianopolis-sc', 'Trindade', 'Rua Lauro Linhares', '820',
    'assets/demo/parceiros/escapemaster/logo.png', true, 'approved'
  );
  v_sul := private.ensure_partner_venue(
    'Escape Master', 'santa-cruz-do-sul-rs', 'Monte Verde', 'Rua Cedro', '319',
    'assets/demo/parceiros/escapemaster/logo.png', true, 'approved'
  );
  v_elementar := private.ensure_partner_venue(
    'Elementar Escape Room', 'santa-maria-rs', 'Nossa Senhora de Lourdes',
    'Rua Antônio Loza', '46',
    'assets/demo/parceiros/elementar/logo.png', true, 'approved'
  );

  perform private.ensure_partner_room(
    v_ninja, 'Incriminados pela Yakuza',
    'Acusados num estúdio de tatuagem, é preciso provar a inocência.',
    'mystery', 6, 2, 60, 'medium', null,
    'assets/demo/parceiros/ninja/yakuza.jpg'
  );
  perform private.ensure_partner_room(
    v_puzzle, 'O Colecionador',
    'Presos na casa de Lindomar dos Anjos e da coleção de bonecas.',
    'terror', 10, 3, 60, 'medium', null,
    'assets/demo/parceiros/puzzle/colecionador.jpg'
  );
  perform private.ensure_partner_room(
    v_puzzle, 'Hacker',
    'Parar o software de Kevin antes que ele ataque bancos e cartões.',
    'mystery', 7, 2, 60, 'medium', null,
    'assets/demo/parceiros/puzzle/hacker.jpg'
  );
  perform private.ensure_partner_room(
    v_puzzle, 'Acerto de Contas',
    'O Motoclube Larapius capturou quem tentou recuperar a moto de Trevas.',
    'mystery', 10, 4, 60, 'medium', null,
    'assets/demo/parceiros/puzzle/acerto.jpg'
  );
  perform private.ensure_partner_room(
    v_puzzle, 'Operação Rússia',
    'Descobrir quem sumiu com o ex-agente da KGB Dimitri Ivanovich.',
    'mystery', 8, 2, 60, 'medium', null,
    'assets/demo/parceiros/puzzle/logo.png'
  );
  perform private.ensure_partner_room(
    v_minos, 'Viagem ao Quarto de Andy',
    'Um brinquedo de Andy foi parar na caixa de doações.',
    'adventure', 8, 2, 60, 'medium', null,
    'assets/demo/parceiros/minos/andy.jpg'
  );
  perform private.ensure_partner_room(
    v_minos, 'O Retorno de Billy',
    'Uma nova série dos jogos do sucessor de John Kramer coloca o grupo à prova.',
    'terror', 6, 2, 60, 'medium', null,
    'assets/demo/parceiros/minos/billy.jpg'
  );
  perform private.ensure_partner_room(
    v_minos, 'Freak Circus',
    'Um número de mágica acaba no Show dos Horrores.',
    'terror', 6, 2, 60, 'medium', null,
    'assets/demo/parceiros/minos/freak.jpg'
  );
  perform private.ensure_partner_room(
    v_synapse, 'Gama Lab',
    'Achar o soro antes que o laboratório de Bruce Banner se destrua.',
    'scienceFiction', 8, 2, 90, 'medium', 8000,
    'assets/demo/parceiros/synapse/gama-lab.jpg'
  );
  perform private.ensure_partner_room(
    v_synapse, 'M4tr1x',
    'Despertar de uma rotina que não é a vida real.',
    'scienceFiction', 6, 2, 90, 'medium', 7000,
    'assets/demo/parceiros/synapse/m4tr1x.jpg'
  );
  perform private.ensure_partner_room(
    v_synapse, 'Teerrifier',
    'Art está solto e caçando o grupo num lugar sombrio.',
    'terror', 12, 2, 90, 'medium', 12000,
    'assets/demo/parceiros/synapse/teerrifier.jpg'
  );
  perform private.ensure_partner_room(
    v_synapse, 'Sequestro',
    'A unidade tática foi rendida antes de achar o sequestrador.',
    'mystery', 4, 2, 90, 'medium', 10000,
    'assets/demo/parceiros/synapse/logo.png'
  );
  perform private.ensure_partner_room(
    v_synapse, 'Experimento',
    'Descobrir o que o Dr. Thing fez antes que o laboratório seja incinerado.',
    'scienceFiction', 5, 2, 90, 'medium', 9000,
    'assets/demo/parceiros/synapse/logo.png'
  );
  perform private.ensure_partner_room(
    v_synapse, 'Box Relíquias do Infinito',
    'Encontrar as seis relíquias e selá-las no Relicário.',
    'adventure', 4, 2, 90, 'medium', 6000,
    'assets/demo/parceiros/synapse/logo.png'
  );
  perform private.ensure_partner_room(
    v_fabrica, 'Projeto Vector',
    'Infiltrar as instalações e descobrir por que o Dr. Dimitri adia o lançamento.',
    'scienceFiction', 8, 2, 60, 'medium', null,
    'assets/demo/parceiros/fabrica/projeto-vector.jpg'
  );
  perform private.ensure_partner_room(
    v_fabrica, 'Crime no Sertão',
    'Corrigir os erros do Delegado Raimundo e achar Xico, filho do prefeito.',
    'mystery', 6, 2, 60, 'medium', null,
    'assets/demo/parceiros/fabrica/crime-no-sertao.jpg'
  );
  perform private.ensure_partner_room(
    v_floripa, 'Operação Volaris',
    'Desvendar uma série de desaparecimentos.',
    'mystery', 6, 2, 60, 'medium', null,
    'assets/demo/parceiros/escapemaster/volaris.jpg'
  );
  perform private.ensure_partner_room(
    v_floripa, 'Boate 319',
    'Detetives contratados para achar Polly.',
    'mystery', 4, 2, 60, 'medium', null,
    'assets/demo/parceiros/escapemaster/boate-319.jpg'
  );
  perform private.ensure_partner_room(
    v_sul, 'Operação Volaris',
    'Desvendar uma série de desaparecimentos.',
    'mystery', 6, 2, 60, 'medium', null,
    'assets/demo/parceiros/escapemaster/volaris.jpg'
  );
  perform private.ensure_partner_room(
    v_sul, 'Boate 319',
    'Detetives contratados para achar Polly.',
    'mystery', 6, 2, 60, 'medium', null,
    'assets/demo/parceiros/escapemaster/boate-319.jpg'
  );
  perform private.ensure_partner_room(
    v_elementar, 'Projeto Arquivado',
    'Uma das duas salas da Elementar Escape Room, em Santa Maria.',
    'mystery', 6, 2, 60, 'medium', 7800,
    'assets/demo/parceiros/elementar/projeto-arquivado.jpg'
  );
  perform private.ensure_partner_room(
    v_elementar, 'A Seleção',
    'Uma das duas salas da Elementar Escape Room, em Santa Maria.',
    'mystery', 5, 2, 60, 'medium', 7800,
    'assets/demo/parceiros/elementar/a-selecao.jpg'
  );
end $$;
