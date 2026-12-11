-- Catálogo público de casas de escape e parceiras ainda sem PagBank.
--
-- A lista nacional fica em venue_catalog, não em venues. Centenas de
-- fichas públicas não precisam de dono, CEP, CNPJ, telefone nem renda.
-- O gatilho venues_link_house_account copia a conta PagBank de outra
-- unidade do mesmo dono. Por isso a ficha sem dono real usa uma conta
-- técnica que não tem PagBank e cuja senha não fica no repositório.
--
-- A Home do jogador só mostra venues.is_partner. Casa sem PagBank
-- continua aprovada e visível, com a reserva desligada no app.

alter table public.venues
  add column if not exists is_partner boolean not null default false;

alter table public.venues
  add column if not exists logo_asset text not null default '';

alter table public.venues
  add column if not exists logo_on_dark boolean not null default false;

comment on column public.venues.is_partner is
  'A Home do jogador só lista parceira aprovada. O catálogo nacional fica de fora.';

comment on column public.venues.logo_asset is
  'Caminho de asset da logo no app. Vazio desenha a foto ou as iniciais.';

-- CEP, documento, telefone e renda continuam obrigatórios depois da
-- reivindicação. Enquanto claimed_at é nulo, a ficha pode nascer sem eles.
alter table public.venues
  alter column postal_code drop not null,
  alter column document_kind drop not null,
  alter column document_number drop not null,
  alter column document_digits drop not null,
  alter column phone drop not null,
  alter column income_value drop not null;

do $$
declare
  v_name text;
  v_def text;
begin
  for v_name, v_def in
    select con.conname, pg_catalog.pg_get_constraintdef(con.oid)
    from pg_catalog.pg_constraint con
    where con.conrelid = 'public.venues'::regclass
      and con.contype = 'c'
  loop
    if v_def ~ 'postal_code'
      or v_def ~ 'document_number'
      or v_def ~ 'document_digits'
      or v_def ~ 'document_kind'
      or v_def ~ 'income_value'
      or v_def ~ '(^|[^a-z_])phone([^a-z_]|$)'
    then
      execute format('alter table public.venues drop constraint %I', v_name);
    end if;
  end loop;
end $$;

alter table public.venues
  add constraint venues_postal_code_check check (
    postal_code is null or postal_code ~ '^[0-9]{8}$'
  ),
  add constraint venues_phone_check check (
    phone is null or phone ~ '^[0-9]{10,13}$'
  ),
  add constraint venues_document_kind_check check (
    document_kind is null or document_kind in ('cpf', 'cnpj')
  ),
  add constraint venues_document_number_check check (
    document_number is null
    or (document_kind = 'cpf' and document_number ~ '^[0-9]{11}$')
    or (document_kind = 'cnpj' and document_number ~ '^[0-9]{14}$')
  ),
  add constraint venues_document_digits_shape check (
    document_digits is null
    or document_digits ~ '^[0-9]{11}$'
    or document_digits ~ '^[0-9]{14}$'
  ),
  add constraint venues_income_value_check check (
    income_value is null or income_value > 0
  ),
  add constraint venues_claimed_requires_fiscal check (
    claimed_at is null
    or (
      postal_code is not null
      and phone is not null
      and document_number is not null
      and income_value is not null
    )
  );

-- Roda depois de venues_normalize, que zera o CEP vazio para ''.
create or replace function private.venues_unclaimed_optional()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  new.postal_code := nullif(new.postal_code, '');
  new.phone := nullif(
    pg_catalog.regexp_replace(coalesce(new.phone, ''), '\D', '', 'g'),
    ''
  );
  if new.document_number is null then
    new.document_digits := null;
    new.document_kind := null;
  end if;
  return new;
end;
$$;

revoke all on function private.venues_unclaimed_optional()
  from public, anon, authenticated;

drop trigger if exists venues_unclaimed_optional on public.venues;
create trigger venues_unclaimed_optional
  before insert or update on public.venues
  for each row execute function private.venues_unclaimed_optional();

alter table public.rooms
  drop constraint if exists rooms_price_cents_check;

do $$
declare
  v_name text;
  v_def text;
begin
  for v_name, v_def in
    select con.conname, pg_catalog.pg_get_constraintdef(con.oid)
    from pg_catalog.pg_constraint con
    where con.conrelid = 'public.rooms'::regclass
      and con.contype = 'c'
      and pg_catalog.pg_get_constraintdef(con.oid) like '%price_cents%'
  loop
    execute format('alter table public.rooms drop constraint %I', v_name);
  end loop;
end $$;

alter table public.rooms
  alter column price_cents drop not null;

alter table public.rooms
  add constraint rooms_price_cents_check check (
    price_cents is null or price_cents between 100 and 500000
  );

comment on column public.rooms.price_cents is
  'Nulo quando a casa não publica preço. O app não mostra o valor de exemplo.';

alter table public.venue_claims
  add column if not exists submitted_document text,
  add column if not exists submitted_phone text,
  add column if not exists submitted_postal_code text,
  add column if not exists submitted_income numeric,
  add column if not exists submitted_address_number text;

alter table public.venue_claims
  drop constraint if exists venue_claims_submitted_document_check,
  drop constraint if exists venue_claims_submitted_phone_check,
  drop constraint if exists venue_claims_submitted_postal_check;

alter table public.venue_claims
  add constraint venue_claims_submitted_document_check check (
    submitted_document is null
    or submitted_document ~ '^[0-9]{11}$'
    or submitted_document ~ '^[0-9]{14}$'
  ),
  add constraint venue_claims_submitted_phone_check check (
    submitted_phone is null or submitted_phone ~ '^[0-9]{10,13}$'
  ),
  add constraint venue_claims_submitted_postal_check check (
    submitted_postal_code is null or submitted_postal_code ~ '^[0-9]{8}$'
  );

create unique index if not exists venue_claims_one_approved
  on public.venue_claims (venue_id)
  where status = 'approved';

create table if not exists public.venue_catalog (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 120),
  city_name text not null check (char_length(city_name) between 2 and 80),
  state_code text not null check (state_code ~ '^[A-Z]{2}$'),
  city_id text references public.cities (id),
  address text not null default '',
  website text not null default '',
  instagram text not null default '',
  source text not null check (char_length(source) between 2 and 80),
  source_url text not null check (char_length(source_url) between 8 and 400),
  name_normalized text not null,
  city_normalized text not null,
  website_key text not null default '',
  instagram_key text not null default '',
  is_partner boolean not null default false,
  venue_id uuid unique references public.venues (id) on delete set null,
  created_at timestamptz not null default pg_catalog.now()
);

comment on table public.venue_catalog is
  'Fichas públicas. O jogador não vê. A parceira aponta para venues.';

create unique index if not exists venue_catalog_name_city_uidx
  on public.venue_catalog (name_normalized, state_code, city_normalized);

create index if not exists venue_catalog_name_trgm
  on public.venue_catalog using gin (name_normalized extensions.gin_trgm_ops);

revoke all on table public.venue_catalog from public, anon, authenticated;
grant select on table public.venue_catalog to service_role;

grant select (is_partner, logo_asset, logo_on_dark)
  on table public.venues to anon, authenticated;

drop view if exists public.venues_vitrine;
create view public.venues_vitrine
with (security_invoker = true) as
select
  id,
  city_id,
  name,
  neighborhood,
  street_address,
  address_number,
  postal_code,
  latitude,
  longitude,
  category,
  badge,
  status,
  created_at,
  receives_payments,
  featured_rank,
  public.venue_finance_ready(id) as finance_ready,
  is_partner,
  logo_asset,
  logo_on_dark
from public.venues;

revoke all on table public.venues_vitrine from public, anon, authenticated;
grant select on table public.venues_vitrine to anon, authenticated, service_role;

-- Conta técnica. A senha é aleatória e não é gravada em lugar nenhum.
do $$
declare
  v_id uuid := 'b7c0a1a1-4c0a-4411-8a11-0000000000c1';
  v_email text := 'partners-unclaimed@catalog.escapematch.invalid';
  v_meta jsonb := '{"display_name":"Catálogo não reivindicado"}'::jsonb;
  v_has_password boolean;
begin
  if exists (
    select 1 from auth.users where id = v_id or email = v_email
  ) then
    return;
  end if;
  select exists (
    select 1
    from information_schema.columns
    where table_schema = 'auth'
      and table_name = 'users'
      and column_name = 'encrypted_password'
  ) into v_has_password;
  if v_has_password then
    insert into auth.users (
      instance_id, id, aud, role, email, encrypted_password,
      email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
      created_at, updated_at, confirmation_token, recovery_token
    )
    select
      '00000000-0000-0000-0000-000000000000',
      v_id,
      'authenticated',
      'authenticated',
      v_email,
      extensions.crypt(
        encode(extensions.gen_random_bytes(32), 'hex'),
        extensions.gen_salt('bf')
      ),
      pg_catalog.now(),
      '{"provider":"email","providers":["email"]}'::jsonb,
      v_meta,
      pg_catalog.now(),
      pg_catalog.now(),
      '',
      ''
    where not exists (select 1 from auth.users where id = v_id);
  else
    insert into auth.users (id, email, raw_user_meta_data)
    values (v_id, v_email, v_meta);
  end if;
end $$;

create or replace function private.catalog_owner_id()
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select id
  from auth.users
  where email = 'partners-unclaimed@catalog.escapematch.invalid'
  limit 1;
$$;

revoke all on function private.catalog_owner_id() from public, anon, authenticated;

-- Casa já existente pelo nome normalizado e pela cidade. Senão cria a
-- ficha aprovada, sem PagBank e sem claimed_at, no dono técnico.
create or replace function private.ensure_partner_venue(
  p_name text,
  p_city_id text,
  p_neighborhood text,
  p_street text,
  p_number text,
  p_logo text,
  p_logo_on_dark boolean,
  p_status text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
  v_owner uuid := private.catalog_owner_id();
  v_lat double precision;
  v_lng double precision;
begin
  select venue.id
    into v_id
  from public.venues venue
  where venue.city_id = p_city_id
    and venue.name_normalized = public.normalize_venue_name(p_name)
    and venue.status not in ('rejected', 'merged')
  limit 1;

  if v_id is null then
    select city.latitude, city.longitude
      into v_lat, v_lng
    from public.cities city
    where city.id = p_city_id;
    if v_lat is null then
      raise exception 'cidade inexistente' using errcode = 'P0002';
    end if;
    insert into public.venues (
      owner_id, city_id, name, neighborhood, street_address, address_number,
      latitude, longitude, status, is_partner, logo_asset, logo_on_dark,
      is_test
    )
    values (
      v_owner, p_city_id, p_name, p_neighborhood, p_street, p_number,
      v_lat, v_lng, p_status, true, p_logo, p_logo_on_dark, false
    )
    returning id into v_id;
  else
    update public.venues
    set
      is_partner = true,
      logo_asset = case when logo_asset = '' then p_logo else logo_asset end,
      logo_on_dark = p_logo_on_dark
    where id = v_id;
  end if;
  return v_id;
end;
$$;

revoke all on function private.ensure_partner_venue(text, text, text, text, text, text, boolean, text)
  from public, anon, authenticated, service_role;

create or replace function private.ensure_partner_room(
  p_venue_id uuid,
  p_name text,
  p_theme text,
  p_category text,
  p_capacity integer,
  p_minimum integer,
  p_duration integer,
  p_difficulty text,
  p_price integer,
  p_photo text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_room uuid;
begin
  select room.id
    into v_room
  from public.rooms room
  where room.venue_id = p_venue_id
    and room.name = p_name
  limit 1;
  if v_room is null then
    insert into public.rooms (
      venue_id, name, theme, category, capacity, minimum_players,
      duration_minutes, difficulty, price_cents
    )
    values (
      p_venue_id, p_name, p_theme, p_category, p_capacity, p_minimum,
      p_duration, p_difficulty, p_price
    )
    returning id into v_room;
  end if;
  if p_photo <> '' and not exists (
    select 1
    from public.room_photos photo
    where photo.room_id = v_room
      and photo.storage_path = p_photo
  ) then
    insert into public.room_photos (room_id, storage_path, sort_order)
    values (v_room, p_photo, 0);
  end if;
end;
$$;

revoke all on function private.ensure_partner_room(
  uuid, text, text, text, integer, integer, integer, text, integer, text
) from public, anon, authenticated, service_role;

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
  -- Quem já existe (Ninja, Synapse, Fábrica) mantém o dono e o status.
  -- A Fábrica em produção já está aprovada e reivindicada, sem PagBank.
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
  -- Em produção a Fábrica já está aprovada e reivindicada, sem PagBank.
  -- Só marca parceira e a logo. Não mexe em status, dono nem conta.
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

  -- Yakuza ainda não está na Ninja de produção. As outras duas já existem.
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

  -- Preços em https://synapseescaperoom.com.br/room-lista.php em 11/12/2026.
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

  -- A Fábrica publica R$ 75 de segunda a sexta e R$ 85 no fim de semana,
  -- na página da casa, não um preço por sala. A coluna fica nula.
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

  -- O site da Escape Master não publica duração nem faixa. 60 min e estes
  -- tetos são os mesmos da demonstração, só para a coluna obrigatória.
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

  -- https://www.elementarescaperoom.com.br/ publica R$ 78 por jogador.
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

create or replace function public.search_venue_catalog(p_query text)
returns table (
  id uuid,
  name text,
  city_name text,
  state_code text,
  city_id text,
  address text,
  website text,
  instagram text,
  is_partner boolean,
  venue_id uuid
)
language sql
stable
security definer
set search_path = ''
as $$
  with q as (
    select public.normalize_venue_name(left(coalesce(p_query, ''), 80)) as norm,
      lower(extensions.unaccent(
        'extensions.unaccent'::regdictionary,
        left(coalesce(p_query, ''), 80)
      )) as raw
  )
  select
    catalog.id,
    catalog.name,
    catalog.city_name,
    catalog.state_code,
    catalog.city_id,
    catalog.address,
    catalog.website,
    catalog.instagram,
    catalog.is_partner,
    catalog.venue_id
  from public.venue_catalog catalog
  cross join q
  where char_length(q.raw) >= 2
    and (
      catalog.name_normalized like '%' || q.norm || '%'
      or catalog.city_normalized like '%' || q.raw || '%'
      or extensions.similarity(catalog.name_normalized, q.norm) >= 0.3
    )
  order by extensions.similarity(catalog.name_normalized, q.norm) desc,
    catalog.name
  limit 20;
$$;

revoke all on function public.search_venue_catalog(text) from public;
grant execute on function public.search_venue_catalog(text) to authenticated, service_role;

-- Só nome e cidade. Documento fica na checagem de cadastro que já existe
-- e não devolve a casa de outro CPF ou CNPJ por esta função.
create or replace function public.suggest_catalog_matches(
  p_name text,
  p_city_id text
)
returns table (
  id uuid,
  name text,
  city_name text,
  state_code text,
  venue_id uuid,
  reason text
)
language sql
stable
security definer
set search_path = ''
as $$
  with city as (
    select cities.id, cities.state_code, cities.name
    from public.cities
    where cities.id = p_city_id
  )
  select
    catalog.id,
    catalog.name,
    catalog.city_name,
    catalog.state_code,
    catalog.venue_id,
    'nome parecido'::text
  from public.venue_catalog catalog
  join city on city.state_code = catalog.state_code
    and lower(extensions.unaccent('extensions.unaccent'::regdictionary, city.name))
      = lower(extensions.unaccent('extensions.unaccent'::regdictionary, catalog.city_name))
  where char_length(public.normalize_venue_name(p_name)) >= 3
    and (
      catalog.name_normalized = public.normalize_venue_name(p_name)
      or extensions.similarity(
        catalog.name_normalized,
        public.normalize_venue_name(p_name)
      ) >= 0.45
    );
$$;

revoke all on function public.suggest_catalog_matches(text, text) from public;
grant execute on function public.suggest_catalog_matches(text, text)
  to authenticated, service_role;

-- Selecionar uma ficha vira pedido pendente. O CNPJ fica no pedido,
-- não na casa, até o Admin aprovar. Duas contas podem pedir a mesma.
create or replace function public.submit_catalog_claim(
  p_catalog_id uuid,
  p_document text,
  p_phone text,
  p_postal_code text,
  p_income numeric,
  p_address_number text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_catalog public.venue_catalog%rowtype;
  v_venue uuid;
  v_owner uuid := private.catalog_owner_id();
  v_doc text := public.normalize_document(p_document);
  v_phone text := nullif(pg_catalog.regexp_replace(coalesce(p_phone, ''), '\D', '', 'g'), '');
  v_cep text := nullif(pg_catalog.regexp_replace(coalesce(p_postal_code, ''), '\D', '', 'g'), '');
  v_number text := coalesce(nullif(pg_catalog.btrim(p_address_number), ''), 'S/N');
  v_id uuid;
  v_lat double precision;
  v_lng double precision;
  v_neighborhood text;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if v_doc is null or (char_length(v_doc) <> 11 and char_length(v_doc) <> 14) then
    raise exception 'documento invalido' using errcode = '22023';
  end if;
  if v_phone is null or v_phone !~ '^[0-9]{10,13}$' then
    raise exception 'telefone invalido' using errcode = '22023';
  end if;
  if v_cep is null or v_cep !~ '^[0-9]{8}$' then
    raise exception 'cep invalido' using errcode = '22023';
  end if;
  if p_income is null or p_income <= 0 then
    raise exception 'renda invalida' using errcode = '22023';
  end if;

  select catalog.*
    into v_catalog
  from public.venue_catalog catalog
  where catalog.id = p_catalog_id
  for update;
  if not found then
    raise exception 'casa nao encontrada' using errcode = 'P0002';
  end if;
  if v_catalog.city_id is null then
    raise exception 'cidade nao cadastrada' using errcode = 'P0002';
  end if;

  v_venue := v_catalog.venue_id;
  if v_venue is null then
    select city.latitude, city.longitude
      into v_lat, v_lng
    from public.cities city
    where city.id = v_catalog.city_id;
    v_neighborhood := nullif(pg_catalog.btrim(v_catalog.city_name), '');
    -- A ficha nasce pendente, no dono técnico, sem parceria.
    -- O Admin é quem marca is_partner ao aprovar a reivindicação.
    perform pg_catalog.set_config('scapematch.catalog_venue', 'on', true);
    insert into public.venues (
      owner_id, city_id, name, neighborhood, street_address, address_number,
      latitude, longitude, status, is_partner, is_test
    )
    values (
      v_owner, v_catalog.city_id, v_catalog.name, v_neighborhood,
      v_catalog.address, v_number, v_lat, v_lng, 'pending', false, false
    )
    returning id into v_venue;
    perform pg_catalog.set_config('scapematch.catalog_venue', 'off', true);
    update public.venue_catalog
    set venue_id = v_venue
    where id = v_catalog.id;
  else
    if exists (
      select 1
      from public.venue_claims claim
      where claim.venue_id = v_venue
        and claim.status = 'approved'
    ) then
      raise exception 'casa ja reivindicada' using errcode = 'P0001';
    end if;
  end if;

  perform pg_catalog.set_config('scapematch.claim_issue', 'on', true);
  insert into public.venue_claims (
    venue_id, claimant_id, note,
    submitted_document, submitted_phone, submitted_postal_code,
    submitted_income, submitted_address_number
  )
  values (
    v_venue, v_uid, 'catalogo',
    v_doc, v_phone, v_cep, p_income, v_number
  )
  returning id into v_id;
  perform pg_catalog.set_config('scapematch.claim_issue', 'off', true);
  return v_id;
exception
  when unique_violation then
    raise exception 'claim already open' using errcode = '23505';
end;
$$;

revoke all on function public.submit_catalog_claim(uuid, text, text, text, numeric, text)
  from public;
grant execute on function public.submit_catalog_claim(uuid, text, text, text, numeric, text)
  to authenticated, service_role;

create or replace function private.review_venue_claim(
  p_claim_id uuid,
  p_decision text
)
returns table (claim_id uuid, status text, venue_id uuid)
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid uuid := auth.uid();
  v_claim public.venue_claims%rowtype;
  v_updated integer;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if not private.is_admin() then
    raise exception 'not admin' using errcode = '42501';
  end if;
  perform private.admin_require();
  if p_decision not in ('approved', 'rejected') then
    raise exception 'invalid decision' using errcode = '22023';
  end if;

  select claim.*
    into v_claim
  from public.venue_claims claim
  where claim.id = p_claim_id
  for update;

  if not found then
    raise exception 'claim not found' using errcode = 'P0002';
  end if;
  if v_claim.status <> 'pending' then
    raise exception 'claim not pending' using errcode = 'P0001';
  end if;

  if p_decision = 'approved' then
    perform 1
    from public.venues house
    where house.id = v_claim.venue_id
    for update;

    update public.venues as house
    set
      owner_id = v_claim.claimant_id,
      claimed_at = pg_catalog.now(),
      status = 'approved',
      is_partner = true,
      document_number = coalesce(house.document_number, v_claim.submitted_document),
      phone = coalesce(house.phone, v_claim.submitted_phone),
      postal_code = coalesce(house.postal_code, v_claim.submitted_postal_code),
      income_value = coalesce(house.income_value, v_claim.submitted_income),
      address_number = case
        when v_claim.submitted_address_number is null then house.address_number
        else v_claim.submitted_address_number
      end
    where house.id = v_claim.venue_id
      and house.claimed_at is null
      and (
        house.status = 'approved'
        or house.status = 'pending'
      )
      and house.owner_id is distinct from v_claim.claimant_id;
    get diagnostics v_updated = row_count;
    if v_updated <> 1 then
      raise exception 'already_claimed' using errcode = 'P0001';
    end if;

    update public.venue_claims as claim
    set
      status = 'approved',
      reviewed_by = v_uid,
      reviewed_at = pg_catalog.now()
    where claim.id = p_claim_id;

    perform pg_catalog.set_config('scapematch.claim_issue', 'on', true);
    update public.venue_claims claim
    set
      status = 'rejected',
      reviewed_at = pg_catalog.now()
    where claim.venue_id = v_claim.venue_id
      and claim.status = 'pending'
      and claim.claimant_id is distinct from v_claim.claimant_id;
    perform pg_catalog.set_config('scapematch.claim_issue', 'off', true);

    update public.venue_catalog as catalog
    set is_partner = true
    where catalog.venue_id = v_claim.venue_id;

    if v_claim.pending_venue_id is not null then
      update public.venues as pending_house
      set
        status = 'merged',
        merged_into = v_claim.venue_id,
        reviewed_by = v_uid,
        reviewed_at = pg_catalog.now()
      where pending_house.id = v_claim.pending_venue_id
        and pending_house.owner_id = v_claim.claimant_id
        and pending_house.status = 'pending';
    end if;
    perform private.venue_claim_audit(
      v_claim.venue_id, v_claim.claimant_id, v_uid, 'approve'
    );
  else
    update public.venue_claims as claim
    set
      status = 'rejected',
      reviewed_by = v_uid,
      reviewed_at = pg_catalog.now()
    where claim.id = p_claim_id;

    perform private.venue_claim_audit(
      v_claim.venue_id, v_claim.claimant_id, v_uid, 'reject'
    );
  end if;

  return query
  select p_claim_id, p_decision, v_claim.venue_id;
end;
$$;

create or replace function public.admin_list_venue_claims()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform private.admin_require();
  return coalesce((
    select pg_catalog.jsonb_agg(row_to_json(s) order by s.created_at)
    from (
      select
        claim.id,
        claim.venue_id,
        venue.name as venue_name,
        claim.claimant_id,
        coalesce(profile.display_name, 'Conta') as claimant_label,
        claim.created_at,
        case when venue.status = 'pending' then 'nova' else 'reivindicacao' end as kind,
        (
          select count(*)
          from public.venue_claims other
          where other.venue_id = claim.venue_id
            and other.status = 'pending'
        ) as pending_count,
        coalesce(duplicate_house.name, '') as duplicate_name,
        (
          venue.official_email is not null
          and pg_catalog.btrim(venue.official_email) <> ''
        ) as has_official_email,
        (
          venue.official_phone is not null
          and pg_catalog.btrim(venue.official_phone) <> ''
        ) as has_official_phone
      from public.venue_claims claim
      join public.venues venue on venue.id = claim.venue_id
      left join public.profiles profile on profile.id = claim.claimant_id
      left join public.venues duplicate_house
        on duplicate_house.id = venue.possible_duplicate_of
      where claim.status = 'pending'
      order by claim.created_at
    ) s
  ), '[]'::jsonb);
end;
$$;
