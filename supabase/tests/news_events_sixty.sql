-- Eventos, expiração, permissão entre casas e pré-cadastro da 60 Minutos.
-- supabase/migrations/20261227164000_news_event_fields.sql
-- supabase/migrations/20261227165000_sixty_minutes_precreate.sql

\set ON_ERROR_STOP on

begin;

do $$
declare
  v_pier uuid;
  v_ursula uuid;
  v_other uuid;
  v_owner uuid;
  v_rooms integer;
  v_news integer;
  v_seen integer;
begin
  select id into v_pier
  from public.venues
  where name = '60 Minutos Píer 21' and city_id = 'brasilia-df';
  select id into v_ursula
  from public.venues
  where name = '60 Minutos Santa Úrsula' and city_id = 'ribeirao-preto-sp';
  if v_pier is null or v_ursula is null then
    raise exception 'unidades da 60 Minutos ausentes';
  end if;

  if (select count(*) from public.venues
      where city_id = 'brasilia-df'
        and name like '60 Minutos %') <> 3 then
    raise exception 'Brasília precisa das 3 unidades';
  end if;

  select count(*) into v_rooms from public.rooms where venue_id = v_pier;
  if v_rooms <> 7 then
    raise exception 'Píer 21 deveria ter 7 salas, veio %', v_rooms;
  end if;
  if (select capacity from public.rooms
      where venue_id = v_pier and name = 'A Casa do Will') <> 6 then
    raise exception 'Casa do Will no Píer usa a faixa da unidade, 3 a 6';
  end if;
  if (select capacity from public.rooms
      where venue_id = (
        select id from public.venues where name = '60 Minutos ParkShopping'
      ) and name = 'Ilha dos Piratas') <> 6 then
    raise exception 'Ilha no ParkShopping é 3 a 6';
  end if;
  if (select capacity from public.rooms
      where venue_id = v_ursula and name = 'Ilha dos Piratas') <> 10 then
    raise exception 'Ilha no Santa Úrsula é 4 a 10';
  end if;

  if exists (
    select 1 from public.venues
    where id in (v_pier, v_ursula)
      and (claimed_at is not null or official_email is not null)
  ) then
    raise exception 'pré-cadastro não pode nascer reivindicado nem com e-mail';
  end if;

  if exists (
    select 1 from public.venues
    where id in (v_pier, v_ursula)
      and public.venue_finance_ready(id)
  ) then
    raise exception 'sem recebimento a casa não pode cobrar';
  end if;

  if not exists (
    select 1 from public.venue_catalog
    where name = '60 Minutos Escape Game'
      and city_id = 'brasilia-df'
      and is_partner
      and venue_id = v_pier
  ) then
    raise exception 'catálogo de Brasília não ficou ligado';
  end if;
  if not exists (
    select 1 from public.venue_catalog
    where name = '60 Minutos Escape Game'
      and city_id = 'ribeirao-preto-sp'
      and is_partner
      and venue_id = v_ursula
  ) then
    raise exception 'catálogo de Ribeirão Preto não ficou ligado';
  end if;
  if exists (
    select 1 from public.venue_catalog
    where name = '60 Minutos Escape Rooms'
      and is_partner
  ) then
    raise exception 'a casa de São Paulo não pode ser ligada no lugar da 60 Minutos';
  end if;

  if not exists (
    select 1 from public.cities_with_active_venues where id = 'brasilia-df'
  ) or not exists (
    select 1 from public.cities_with_active_venues where id = 'ribeirao-preto-sp'
  ) then
    raise exception 'Brasília e Ribeirão Preto precisam aparecer para o jogador';
  end if;

  select count(*) into v_news
  from public.news_items
  where title = 'Passaporte de Férias';
  if v_news <> 2 then
    raise exception 'Passaporte de Férias deveria ter 2 linhas, veio %', v_news;
  end if;
  if exists (
    select 1 from public.news_items
    where title ilike '%esfolador%' or summary ilike '%esfolador noel%'
  ) then
    raise exception 'Esfolador Noel não pode ser publicado';
  end if;
end $$;

-- Casa pré-criada sem e-mail: adoção não exige código.
insert into auth.users (id, email, raw_user_meta_data)
values (
  '60b11111-1111-4111-8111-000000000001',
  'dona-sem-email@example.com',
  '{"display_name":"Dona"}'
);

select set_config('request.jwt.claim.sub', '60b11111-1111-4111-8111-000000000001', true);
select set_config('request.jwt.claim.aal', 'aal1', true);
set local role authenticated;

do $$
declare
  v_pier uuid;
  v_out record;
begin
  select id into v_pier from public.venues where name = '60 Minutos Píer 21';
  select * into v_out
  from public.adopt_precreated_venue(
    v_pier,
    '60 Minutos Píer 21',
    'brasilia-df',
    'Asa Sul',
    'Shopping Pier 21, Piso L1',
    'P05',
    '70000000',
    '61999990000',
    '39053344705',
    1000,
    null
  );
  if v_out.outcome is distinct from 'admin' then
    raise exception 'sem e-mail o pedido deveria ir ao admin: %', v_out.outcome;
  end if;
  if not exists (
    select 1 from public.venue_claims
    where venue_id = v_pier
      and claimant_id = '60b11111-1111-4111-8111-000000000001'
  ) then
    raise exception 'reivindicação sem e-mail não ficou pendente';
  end if;
end $$;

reset role;

-- Evento expirado some para o anônimo e continua para o dono.
insert into public.news_items (
  id, venue_id, title, summary, category, starts_at, ends_at, location
)
select
  '60a11111-1111-4111-8111-000000000199',
  id,
  'Evento vencido',
  'Já terminou e não deve aparecer para o jogador.',
  'event',
  now() - interval '3 days',
  now() - interval '1 day',
  'ParkShopping'
from public.venues
where name = '60 Minutos ParkShopping';

set local role anon;
do $$
declare
  v_seen integer;
begin
  select count(*) into v_seen
  from public.news_items
  where id = '60a11111-1111-4111-8111-000000000199';
  if v_seen <> 0 then
    raise exception 'evento expirado ainda aparece para o anônimo';
  end if;
  select count(*) into v_seen
  from public.news_items
  where title = 'Passaporte de Férias';
  if v_seen <> 2 then
    raise exception 'Passaporte vigente sumiu para o anônimo';
  end if;
end $$;
reset role;

-- Dono de uma casa não grava evento de outra.
insert into auth.users (id, email, raw_user_meta_data)
values (
  '60b22222-2222-4222-8222-000000000002',
  'outra-casa@example.com',
  '{"display_name":"Outra"}'
);
insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, phone, document_kind, document_number, document_digits,
  income_value, latitude, longitude, status, claimed_at
) values (
  '60c11111-1111-4111-8111-000000000001',
  '60b22222-2222-4222-8222-000000000002',
  'brasilia-df',
  'Casa Alheia Teste',
  'Asa Norte',
  'Rua Teste',
  '1',
  '70000000',
  '61988887777',
  'cpf',
  '15350946056',
  '15350946056',
  1000,
  -15.78,
  -47.93,
  'approved',
  now()
);

select set_config('request.jwt.claim.sub', '60b22222-2222-4222-8222-000000000002', true);
set local role authenticated;
do $$
declare
  v_pier uuid;
  v_ok boolean := false;
begin
  select id into v_pier from public.venues where name = '60 Minutos Píer 21';
  begin
    insert into public.news_items (venue_id, title, summary, category)
    values (v_pier, 'Invasao', 'Nao pode gravar na casa alheia.', 'event');
  exception when others then
    v_ok := true;
  end;
  if not v_ok then
    raise exception 'outra casa conseguiu publicar evento na 60 Minutos';
  end if;
  if exists (
    select 1 from public.news_items
    where venue_id = v_pier and title = 'Invasao'
  ) then
    raise exception 'evento alheio ficou gravado';
  end if;
end $$;
reset role;

rollback;
