-- Corrige o vínculo do catálogo da 60 Minutos em Ribeirão Preto.
-- A migration 20261227165000 já aplicada usou o id
-- 9f1a9ded-0338-4661-a3d5-b7fd39a912d4. Em produção esse id é a
-- Escape 60 de Cuiabá/MT, não a 60 Minutos de Ribeirão Preto.
-- Não altera as migrations já aplicadas. Não cria tabela.
-- Não aplicar no projeto remoto neste PR.

do $$
declare
  v_ursula uuid;
  v_ribeirao integer;
begin
  select venue.id into v_ursula
  from public.venues venue
  where venue.name = '60 Minutos Santa Úrsula'
    and venue.city_id = 'ribeirao-preto-sp';

  -- Só devolve a ficha se nome, cidade e UF forem da Escape 60 de
  -- Cuiabá e ela ainda estiver no estado errado. city_id volta a
  -- cuiaba-mt, o mesmo valor que o import do catálogo atribui.
  update public.venue_catalog catalog
  set
    is_partner = false,
    venue_id = null,
    city_id = 'cuiaba-mt'
  where catalog.name = 'Escape 60'
    and catalog.city_name = 'Cuiabá'
    and catalog.state_code = 'MT'
    and catalog.name_normalized = '60'
    and catalog.city_normalized = 'cuiaba'
    and catalog.is_partner = true
    and catalog.city_id = 'ribeirao-preto-sp'
    and (
      catalog.venue_id is null
      or catalog.venue_id = v_ursula
    );

  if v_ursula is null then
    return;
  end if;

  -- A ficha certa é a 60 Minutos Escape Game de Ribeirão Preto/SP.
  -- São Paulo ("60 Minutos Escape Rooms") e as outras Escape 60
  -- ficam de fora porque cidade e UF não batem.
  update public.venue_catalog catalog
  set
    is_partner = true,
    venue_id = v_ursula,
    city_id = 'ribeirao-preto-sp'
  where catalog.name = '60 Minutos Escape Game'
    and catalog.city_name = 'Ribeirão Preto'
    and catalog.state_code = 'SP'
    and catalog.city_normalized = 'ribeirao preto'
    and (catalog.venue_id is null or catalog.venue_id = v_ursula);

  get diagnostics v_ribeirao = row_count;

  -- Banco novo: a migration antiga pode ter gravado a ficha de
  -- Ribeirão com o id que em produção é de Cuiabá. Sem a linha
  -- importada, cria a ficha certa pelo nome, cidade e UF.
  if v_ribeirao = 0 then
    insert into public.venue_catalog (
      name, city_name, state_code, city_id, address, website, instagram,
      source, source_url, name_normalized, city_normalized, website_key,
      instagram_key, is_partner, venue_id
    )
    select
      '60 Minutos Escape Game',
      'Ribeirão Preto',
      'SP',
      'ribeirao-preto-sp',
      'Shopping Santa Úrsula, Higienópolis',
      'https://www.60minutosescape.com/missoes-ssu',
      'https://www.instagram.com/60minutos.escape/',
      'site oficial',
      'https://www.60minutosescape.com/',
      '60 minutos',
      'ribeirao preto',
      '60minutosescape.com/missoes-ssu',
      '60minutos.escape',
      true,
      v_ursula
    where not exists (
      select 1
      from public.venue_catalog catalog
      where catalog.name = '60 Minutos Escape Game'
        and catalog.city_name = 'Ribeirão Preto'
        and catalog.state_code = 'SP'
    );
  end if;
end $$;
