-- Pré-cadastro da 60 Minutos Escape Game (Brasília e Ribeirão Preto).
-- Quatro unidades, salas e fotos oficiais do site lido em 27/12/2026.
-- Dono técnico do catálogo, claimed_at nulo, sem e-mail oficial: a casa
-- reivindica depois pelo caminho manual ou pela adoção, sem código.
-- is_partner só coloca a ficha na vitrine, como as outras pré-criadas.
-- Não há aceite escrito de parceria. Sem PagBank, a cobrança continua
-- desligada e o jogador vê "Reservas em breve".
-- Liga as fichas já existentes do catálogo nacional.
-- Não publica o Esfolador Noel, que já passou.
-- Não aplicar no projeto remoto neste PR.

do $$
declare
  v_pier uuid;
  v_park uuid;
  v_tagua uuid;
  v_ursula uuid;
  v_owner uuid := private.catalog_owner_id();
begin
  if v_owner is null then
    raise exception 'dono técnico do catálogo ausente';
  end if;

  v_pier := private.ensure_partner_venue(
    '60 Minutos Píer 21', 'brasilia-df', 'Asa Sul',
    'Shopping Pier 21, Piso L1', 'P05',
    'assets/demo/parceiros/60minutos/logo.png', true, 'approved'
  );
  v_park := private.ensure_partner_venue(
    '60 Minutos ParkShopping', 'brasilia-df', 'Guará',
    'ParkShopping, 3º Piso', '',
    'assets/demo/parceiros/60minutos/logo.png', true, 'approved'
  );
  v_tagua := private.ensure_partner_venue(
    '60 Minutos Taguatinga', 'brasilia-df', 'Taguatinga',
    'Taguatinga Shopping, 3º Piso', '3036',
    'assets/demo/parceiros/60minutos/logo.png', true, 'approved'
  );
  v_ursula := private.ensure_partner_venue(
    '60 Minutos Santa Úrsula', 'ribeirao-preto-sp', 'Higienópolis',
    'Shopping Santa Úrsula, 2º Piso', '',
    'assets/demo/parceiros/60minutos/logo.png', true, 'approved'
  );

  update public.venues
  set
    cover_image_path = 'assets/images/venues/60minutos-cover.jpg',
    official_email = null,
    official_phone = null,
    claimed_at = null,
    badge = null
  where id in (v_pier, v_park, v_tagua, v_ursula)
    and owner_id = v_owner;

  -- ensure_partner_venue copia o centro da cidade. Cada unidade fica no
  -- shopping, com coordenada conferida no mapa do próprio centro comercial.
  update public.venues set latitude = -15.81837, longitude = -47.87461
  where id = v_pier and owner_id = v_owner;
  update public.venues set latitude = -15.83340, longitude = -47.95487
  where id = v_park and owner_id = v_owner;
  update public.venues set latitude = -15.84145, longitude = -48.04401
  where id = v_tagua and owner_id = v_owner;
  update public.venues set latitude = -21.18246, longitude = -47.80819
  where id = v_ursula and owner_id = v_owner;

  -- Píer 21. Faixas da página da unidade, não as da lista geral.
  perform private.ensure_partner_room(
    v_pier, 'A Busca pelo Santo Graal', 'O início da maldição.',
    'adventure', 8, 4, 60, 'medium', 8490,
    'assets/demo/parceiros/verticais/60minutos-santo-graal-vertical.jpg'
  );
  perform private.ensure_partner_room(
    v_pier, 'Operação Hora Zero', 'O inimigo tem muitas faces.',
    'mystery', 8, 4, 60, 'medium', 8490,
    'assets/demo/parceiros/verticais/60minutos-hora-zero-vertical.jpg'
  );
  perform private.ensure_partner_room(
    v_pier, 'Pandemia K-13', 'O mundo precisa de um herói.',
    'scienceFiction', 8, 3, 60, 'hard', 8490,
    'assets/demo/parceiros/verticais/60minutos-pandemia-k13-vertical.jpg'
  );
  perform private.ensure_partner_room(
    v_pier, 'Projeto Chronnos', 'Um novo paradoxo temporal. Dois caminhos na mesma sala.',
    'scienceFiction', 6, 3, 60, 'hard', 8490,
    'assets/demo/parceiros/verticais/60minutos-projeto-chronnos-vertical.jpg'
  );
  perform private.ensure_partner_room(
    v_pier, 'A Casa do Will', 'A busca pelo garoto desaparecido.',
    'mystery', 6, 3, 60, 'medium', 8490,
    'assets/demo/parceiros/verticais/60minutos-casa-do-will-vertical.jpg'
  );
  perform private.ensure_partner_room(
    v_pier, 'O Devorador de Mentes', 'A ameaça do Mind Flayer.',
    'mystery', 8, 3, 60, 'hard', 8490,
    'assets/demo/parceiros/verticais/60minutos-devorador-mentes-vertical.jpg'
  );
  perform private.ensure_partner_room(
    v_pier, 'Cativeiro', 'O Esfolador de Santa Bárbara. 12 anos.',
    'mystery', 8, 4, 60, 'hard', 8490,
    'assets/demo/parceiros/verticais/60minutos-cativeiro-vertical.jpg'
  );

  -- ParkShopping. Ilha 3–6 e FNAF 3–6 nesta unidade.
  perform private.ensure_partner_room(
    v_park, 'Ilha dos Piratas', 'O tesouro de Gol D. Roger.',
    'adventure', 6, 3, 60, 'medium', 8490,
    'assets/demo/parceiros/verticais/60minutos-ilha-dos-piratas-vertical.jpg'
  );
  perform private.ensure_partner_room(
    v_park, 'A Profecia do Orbe Mágico', 'Desvende o segredo do Ministério da Magia.',
    'adventure', 8, 4, 60, 'medium', 8490,
    'assets/demo/parceiros/verticais/60minutos-orbe-magico-vertical.jpg'
  );
  perform private.ensure_partner_room(
    v_park, 'O Anel do Poder', 'O Mago Cinzento os convoca.',
    'adventure', 8, 4, 60, 'hard', 8490,
    'assets/demo/parceiros/verticais/60minutos-anel-do-poder-vertical.jpg'
  );
  perform private.ensure_partner_room(
    v_park, 'Scape Wars', 'O resgate da lendária Millenium.',
    'scienceFiction', 8, 4, 60, 'medium', 8490,
    'assets/demo/parceiros/verticais/60minutos-scape-wars-vertical.jpg'
  );
  perform private.ensure_partner_room(
    v_park, 'Matadouro', 'Ele sempre esteve observando. 12 anos.',
    'mystery', 8, 4, 60, 'hard', 8490,
    'assets/demo/parceiros/verticais/60minutos-matadouro-vertical.jpg'
  );
  perform private.ensure_partner_room(
    v_park, 'FNAF', 'Última noite com Freddy. 12 anos.',
    'mystery', 6, 3, 60, 'hard', 8490,
    'assets/demo/parceiros/verticais/60minutos-fnaf-vertical.jpg'
  );
  perform private.ensure_partner_room(
    v_park, 'A Ameaça Zumbi', 'O perigo está em todo lugar. 12 anos.',
    'mystery', 10, 4, 60, 'hard', 8490,
    'assets/demo/parceiros/verticais/60minutos-ameaca-zumbi-vertical.jpg'
  );

  perform private.ensure_partner_room(
    v_tagua, 'Museu dos Mistérios', 'Tudo por um biscoito.',
    'mystery', 6, 2, 60, 'medium', 8490,
    'assets/demo/parceiros/verticais/60minutos-museu-misterios-vertical.jpg'
  );
  perform private.ensure_partner_room(
    v_tagua, 'Escape Story', 'Resgate ao Xerife.',
    'adventure', 6, 2, 60, 'medium', 8490,
    'assets/demo/parceiros/verticais/60minutos-escape-story-vertical.jpg'
  );

  -- Santa Úrsula. Ilha 4–10, Hora Zero 3–8 e FNAF 3–8 nesta unidade.
  perform private.ensure_partner_room(
    v_ursula, 'Ilha dos Piratas', 'O tesouro de Gol D. Roger.',
    'adventure', 10, 4, 60, 'medium', 8490,
    'assets/demo/parceiros/verticais/60minutos-ilha-dos-piratas-vertical.jpg'
  );
  perform private.ensure_partner_room(
    v_ursula, 'A Profecia do Orbe Mágico', 'Desvende o segredo do Ministério da Magia.',
    'adventure', 8, 4, 60, 'medium', 8490,
    'assets/demo/parceiros/verticais/60minutos-orbe-magico-vertical.jpg'
  );
  perform private.ensure_partner_room(
    v_ursula, 'A Busca pelo Santo Graal', 'O início da maldição.',
    'adventure', 8, 4, 60, 'medium', 8490,
    'assets/demo/parceiros/verticais/60minutos-santo-graal-vertical.jpg'
  );
  perform private.ensure_partner_room(
    v_ursula, 'Operação Hora Zero', 'O inimigo tem muitas faces.',
    'mystery', 8, 3, 60, 'medium', 8490,
    'assets/demo/parceiros/verticais/60minutos-hora-zero-vertical.jpg'
  );
  perform private.ensure_partner_room(
    v_ursula, 'Cativeiro', 'O Esfolador de Santa Bárbara. 12 anos.',
    'mystery', 8, 4, 60, 'hard', 8490,
    'assets/demo/parceiros/verticais/60minutos-cativeiro-vertical.jpg'
  );
  perform private.ensure_partner_room(
    v_ursula, 'FNAF', 'Última noite com Freddy. 12 anos.',
    'mystery', 8, 3, 60, 'hard', 8490,
    'assets/demo/parceiros/verticais/60minutos-fnaf-vertical.jpg'
  );

  update public.rooms
  set vertical_image_path = photo.storage_path
  from public.room_photos photo
  where photo.room_id = public.rooms.id
    and public.rooms.venue_id in (v_pier, v_park, v_tagua, v_ursula)
    and public.rooms.vertical_image_path is null;

  -- Catálogo nacional: reaproveita a ficha da cidade. Não cria outra
  -- "60 Minutos Escape Rooms" de São Paulo nem Escape 60.
  insert into public.venue_catalog (
    id, name, city_name, state_code, city_id, address, website, instagram,
    source, source_url, name_normalized, city_normalized, website_key,
    instagram_key, is_partner, venue_id
  )
  select
    'cbcfdc75-c76e-4580-934f-1f2960594d25',
    '60 Minutos Escape Game', 'Brasília', 'DF', 'brasilia-df',
    'Shopping Pier 21, ParkShopping e Taguatinga Shopping',
    'https://www.60minutosescape.com/',
    'https://www.instagram.com/60minutos.escape/',
    'site oficial', 'https://www.60minutosescape.com/',
    public.normalize_venue_name('60 Minutos Escape Game'),
    'brasilia', '60minutosescape.com', '60minutos.escape',
    true, v_pier
  where not exists (
    select 1 from public.venue_catalog
    where id = 'cbcfdc75-c76e-4580-934f-1f2960594d25'
       or (
         name_normalized = public.normalize_venue_name('60 Minutos Escape Game')
         and state_code = 'DF'
         and city_normalized = 'brasilia'
       )
  );

  insert into public.venue_catalog (
    id, name, city_name, state_code, city_id, address, website, instagram,
    source, source_url, name_normalized, city_normalized, website_key,
    instagram_key, is_partner, venue_id
  )
  select
    '9f1a9ded-0338-4661-a3d5-b7fd39a912d4',
    '60 Minutos Escape Game', 'Ribeirão Preto', 'SP', 'ribeirao-preto-sp',
    'Shopping Santa Úrsula, Higienópolis',
    'https://www.60minutosescape.com/',
    'https://www.instagram.com/60minutos.escape/',
    'site oficial', 'https://www.60minutosescape.com/',
    public.normalize_venue_name('60 Minutos Escape Game'),
    'ribeirao preto', '60minutosescape.com', '60minutos.escape',
    true, v_ursula
  where not exists (
    select 1 from public.venue_catalog
    where id = '9f1a9ded-0338-4661-a3d5-b7fd39a912d4'
       or (
         name_normalized = public.normalize_venue_name('60 Minutos Escape Game')
         and state_code = 'SP'
         and city_normalized = 'ribeirao preto'
       )
  );

  update public.venue_catalog
  set is_partner = true, venue_id = v_pier, city_id = 'brasilia-df'
  where (
      id = 'cbcfdc75-c76e-4580-934f-1f2960594d25'
      or (
        name_normalized = public.normalize_venue_name('60 Minutos Escape Game')
        and state_code = 'DF'
        and city_normalized = 'brasilia'
      )
    )
    and (venue_id is null or venue_id = v_pier);

  update public.venue_catalog
  set is_partner = true, venue_id = v_ursula, city_id = 'ribeirao-preto-sp'
  where (
      id = '9f1a9ded-0338-4661-a3d5-b7fd39a912d4'
      or (
        name_normalized = public.normalize_venue_name('60 Minutos Escape Game')
        and state_code = 'SP'
        and city_normalized = 'ribeirao preto'
      )
    )
    and (venue_id is null or venue_id = v_ursula);

  -- Passaporte de Férias, janeiro de 2027. Uma linha por cidade, para
  -- Brasília não repetir o mesmo evento em três unidades.
  insert into public.news_items (
    id, venue_id, title, summary, category, image_url, source_kind,
    source_url, published_at, starts_at, ends_at, location, event_url
  )
  values
  (
    '60a11111-1111-4111-8111-000000000101',
    v_pier,
    'Passaporte de Férias',
    'Jogue três vezes em janeiro e registre cada visita no site da casa. Na terceira visita, o jogador ganha 1 adesivo personalizado, 1 foto do Escape Photo e 1 selo digital. As três visitas devem acontecer em janeiro.',
    'event',
    'assets/images/venues/60minutos-news.jpg',
    'instagram',
    'https://www.instagram.com/60minutos.escape/',
    timestamptz '2026-12-21 17:50:00-03',
    timestamptz '2027-01-01 00:00:00-03',
    timestamptz '2027-01-31 23:59:59-03',
    'Píer 21, ParkShopping e Taguatinga, Brasília',
    'https://www.60minutosescape.com/'
  ),
  (
    '60a11111-1111-4111-8111-000000000102',
    v_ursula,
    'Passaporte de Férias',
    'Jogue três vezes em janeiro e registre cada visita no site da casa. Na terceira visita, o jogador ganha 1 adesivo personalizado, 1 foto do Escape Photo e 1 selo digital. As três visitas devem acontecer em janeiro.',
    'event',
    'assets/images/venues/60minutos-news.jpg',
    'instagram',
    'https://www.instagram.com/60minutos.escape/',
    timestamptz '2026-12-21 17:50:00-03',
    timestamptz '2027-01-01 00:00:00-03',
    timestamptz '2027-01-31 23:59:59-03',
    'Shopping Santa Úrsula, Ribeirão Preto',
    'https://www.60minutosescape.com/'
  )
  on conflict (id) do nothing;
end $$;
