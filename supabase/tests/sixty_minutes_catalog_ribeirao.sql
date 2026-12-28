-- Caso real: o id antigo da migration da 60 Minutos é a Escape 60
-- de Cuiabá. A ficha certa de Ribeirão Preto precisa ficar ligada
-- à Santa Úrsula. São Paulo e as outras Escape 60 não mudam.
-- supabase/migrations/20261228114500_sixty_minutes_catalog_ribeirao.sql

\set ON_ERROR_STOP on

begin;

do $$
declare
  v_ursula uuid;
  v_pier uuid;
begin
  select id into v_ursula
  from public.venues
  where name = '60 Minutos Santa Úrsula'
    and city_id = 'ribeirao-preto-sp';
  select id into v_pier
  from public.venues
  where name = '60 Minutos Píer 21'
    and city_id = 'brasilia-df';
  if v_ursula is null or v_pier is null then
    raise exception 'unidades da 60 Minutos ausentes';
  end if;

  -- Banco novo: a ficha de Ribeirão já sai ligada, sem o id de Cuiabá
  -- apontar para outra casa.
  if not exists (
    select 1 from public.venue_catalog
    where name = '60 Minutos Escape Game'
      and city_name = 'Ribeirão Preto'
      and state_code = 'SP'
      and city_id = 'ribeirao-preto-sp'
      and is_partner
      and venue_id = v_ursula
  ) then
    raise exception 'banco novo: Ribeirão Preto não ficou ligado à Santa Úrsula';
  end if;
  if exists (
    select 1 from public.venue_catalog
    where name = 'Escape 60'
      and city_name = 'Cuiabá'
      and state_code = 'MT'
      and (is_partner or venue_id is not null or city_id is distinct from 'cuiaba-mt')
  ) then
    raise exception 'banco novo: Escape 60 de Cuiabá não pode nascer ligada';
  end if;
  if not exists (
    select 1 from public.venue_catalog
    where name = '60 Minutos Escape Game'
      and city_id = 'brasilia-df'
      and is_partner
      and venue_id = v_pier
  ) then
    raise exception 'Brasília precisa continuar ligada ao Píer 21';
  end if;
end $$;

-- Recria o estado de produção: o id antigo é Cuiabá, no estado errado.
delete from public.venue_catalog
where name = '60 Minutos Escape Game'
  and city_name = 'Ribeirão Preto'
  and state_code = 'SP';

insert into public.venue_catalog (
  id, name, city_name, state_code, city_id, address, website, instagram,
  source, source_url, name_normalized, city_normalized, website_key,
  instagram_key, is_partner, venue_id
) values
(
  '9f1a9ded-0338-4661-a3d5-b7fd39a912d4',
  'Escape 60',
  'Cuiabá',
  'MT',
  'ribeirao-preto-sp',
  'Av. Dom Bosco, 1751 - Goiabeiras',
  'https://escape60.com.br/unidades/mato-grosso-cuiaba/',
  'https://www.instagram.com/escape60oficial/',
  'escapersbr',
  'https://www.escapersbr.com/para-jogar/mato-grosso/cuiab%C3%A1',
  '60',
  'cuiaba',
  'escape60.com.br/unidades/mato-grosso-cuiaba',
  'escape60oficial',
  true,
  (select id from public.venues where name = '60 Minutos Santa Úrsula' and city_id = 'ribeirao-preto-sp')
),
(
  'ec5b4180-b5c2-4582-8f58-7956d41fc89d',
  '60 Minutos Escape Game',
  'Ribeirão Preto',
  'SP',
  'ribeirao-preto-sp',
  'R. São José, 933 - Higienópolis',
  'https://www.60minutosescape.com/missoes-ssu',
  'https://www.instagram.com/60minutos.escape/',
  'escapersbr',
  'https://www.escapersbr.com/para-jogar/s%C3%A3o-paulo/ribeir%C3%A3o-preto',
  '60 minutos',
  'ribeirao preto',
  '60minutosescape.com/missoes-ssu',
  '60minutos.escape',
  false,
  null
),
(
  '31e32cba-bc14-4681-9750-a0fc55f63331',
  '60 Minutos Escape Rooms',
  'São Paulo',
  'SP',
  'sao-paulo',
  'R. Vieira de Morais, 1438 - Campo Belo',
  'https://www.sessentaminutos.com.br/',
  'https://www.instagram.com/sessenta.minutos/',
  'escapersbr',
  'https://www.escapersbr.com/para-jogar/s%C3%A3o-paulo/s%C3%A3o-paulo-cid',
  '60 minutos',
  'sao paulo',
  'sessentaminutos.com.br',
  'sessenta.minutos',
  false,
  null
),
(
  '834b8248-6938-4193-882d-041c0f9231db',
  'Escape 60',
  'Curitiba',
  'PR',
  'curitiba',
  'Av. Pres. Getúlio Vargas, 1405 - Rebouças',
  'https://escape60.com.br/unidades/unidade-parana-curitiba/',
  'https://www.instagram.com/escape60oficial/',
  'escapersbr',
  'https://www.escapersbr.com/para-jogar/paran%C3%A1/curitiba',
  '60',
  'curitiba',
  'escape60.com.br/unidades/unidade-parana-curitiba',
  'escape60oficial',
  false,
  null
);

\ir ../migrations/20261228114500_sixty_minutes_catalog_ribeirao.sql
\ir ../migrations/20261228114500_sixty_minutes_catalog_ribeirao.sql

do $$
declare
  v_ursula uuid;
begin
  select id into v_ursula
  from public.venues
  where name = '60 Minutos Santa Úrsula'
    and city_id = 'ribeirao-preto-sp';

  if not exists (
    select 1 from public.venue_catalog
    where id = '9f1a9ded-0338-4661-a3d5-b7fd39a912d4'
      and name = 'Escape 60'
      and city_name = 'Cuiabá'
      and state_code = 'MT'
      and city_id = 'cuiaba-mt'
      and is_partner = false
      and venue_id is null
  ) then
    raise exception 'Escape 60 de Cuiabá não voltou ao catálogo de Cuiabá';
  end if;

  if not exists (
    select 1 from public.venue_catalog
    where id = 'ec5b4180-b5c2-4582-8f58-7956d41fc89d'
      and name = '60 Minutos Escape Game'
      and city_name = 'Ribeirão Preto'
      and state_code = 'SP'
      and city_id = 'ribeirao-preto-sp'
      and is_partner = true
      and venue_id = v_ursula
  ) then
    raise exception 'ficha certa de Ribeirão Preto não ficou ligada à Santa Úrsula';
  end if;

  if exists (
    select 1 from public.venue_catalog
    where id = '31e32cba-bc14-4681-9750-a0fc55f63331'
      and (is_partner or venue_id is not null or city_id is distinct from 'sao-paulo')
  ) then
    raise exception '60 Minutos Escape Rooms de São Paulo não pode mudar';
  end if;

  if exists (
    select 1 from public.venue_catalog
    where id = '834b8248-6938-4193-882d-041c0f9231db'
      and (is_partner or venue_id is not null or city_id is distinct from 'curitiba')
  ) then
    raise exception 'Escape 60 de Curitiba não pode mudar';
  end if;

  -- A lista pública da cidade usa city_id e is_partner.
  if exists (
    select 1 from public.venue_catalog
    where city_id = 'ribeirao-preto-sp'
      and name = 'Escape 60'
  ) then
    raise exception 'Escape 60 de Cuiabá ainda aparece em Ribeirão Preto';
  end if;
  if not exists (
    select 1 from public.venue_catalog
    where city_id = 'cuiaba-mt'
      and name = 'Escape 60'
      and is_partner = false
  ) then
    raise exception 'Cuiabá precisa voltar a listar a Escape 60 como casa ainda não parceira';
  end if;
end $$;

rollback;
