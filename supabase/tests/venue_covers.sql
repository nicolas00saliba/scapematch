-- Capa da casa: coluna, CHECK, vitrine, bucket, políticas e trava do parceiro.
-- supabase/migrations/20261219234237_20261219223000_venue_covers.sql

\set ON_ERROR_STOP on

do $$
declare
  v_public boolean;
  v_limit bigint;
  v_policies integer;
  v_minos text;
  v_other uuid := 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
begin
  if not exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'venues'
      and column_name = 'cover_image_path'
  ) then
    raise exception 'venues.cover_image_path não existe';
  end if;

  if not exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'venues_vitrine'
      and column_name = 'cover_image_path'
  ) then
    raise exception 'venues_vitrine sem cover_image_path';
  end if;

  if not has_column_privilege('anon', 'public.venues', 'cover_image_path', 'select')
    or not has_column_privilege(
      'authenticated', 'public.venues', 'cover_image_path', 'select'
    )
  then
    raise exception 'anon ou authenticated sem select em cover_image_path';
  end if;

  select cover_image_path into v_minos
  from public.venues
  where name = 'Minos Escape Room' and city_id = 'curitiba' and is_partner
  limit 1;
  if v_minos is distinct from 'assets/images/venues/minos-cover.jpg' then
    raise exception 'backfill da Minos falhou: %', v_minos;
  end if;

  if (
    select count(*) from public.venues
    where is_partner
      and cover_image_path like 'assets/images/venues/%-cover.jpg'
  ) < 8 then
    raise exception 'backfill não cobriu as 8 casas parceiras';
  end if;

  begin
    update public.venues
    set cover_image_path = v_other::text || '/cover.jpg'
    where name = 'Minos Escape Room' and city_id = 'curitiba';
    raise exception 'CHECK deixou apontar para capa de outra casa';
  exception
    when check_violation then
      null;
  end;

  begin
    update public.venues
    set cover_image_path = 'https://evil.example/cover.jpg'
    where name = 'Minos Escape Room' and city_id = 'curitiba';
    raise exception 'CHECK deixou URL absoluta';
  exception
    when check_violation then
      null;
  end;

  update public.venues
  set cover_image_path = id::text || '/cover.jpg'
  where name = 'Minos Escape Room' and city_id = 'curitiba';

  update public.venues
  set cover_image_path = 'assets/images/venues/minos-cover.jpg'
  where name = 'Minos Escape Room' and city_id = 'curitiba';

  select public, file_size_limit
    into v_public, v_limit
  from storage.buckets
  where id = 'venue-covers';
  if v_public is not false or v_limit is distinct from 10485760 then
    raise exception 'bucket venue-covers fora do combinado';
  end if;

  select count(*) into v_policies
  from pg_policies
  where schemaname = 'storage'
    and tablename = 'objects'
    and policyname in (
      'venue_covers_storage_read',
      'venue_covers_storage_insert',
      'venue_covers_storage_update',
      'venue_covers_storage_delete'
    );
  if v_policies <> 4 then
    raise exception 'faltam políticas do bucket venue-covers: %', v_policies;
  end if;
end $$;

insert into auth.users (id, email, raw_user_meta_data)
values
  (
    'aa111111-1111-4111-8111-111111111111',
    'dono-capa@example.com',
    '{"display_name":"Dono Capa"}'
  ),
  (
    'aa222222-2222-4222-8222-222222222222',
    'adota-capa@example.com',
    '{"display_name":"Adota Capa"}'
  )
on conflict (id) do nothing;

insert into public.profiles (id, display_name)
values
  ('aa111111-1111-4111-8111-111111111111', 'Dono Capa'),
  ('aa222222-2222-4222-8222-222222222222', 'Adota Capa')
on conflict (id) do nothing;

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status, is_partner, cover_image_path
) values (
  'aa311111-1111-4111-8111-111111111111',
  'aa111111-1111-4111-8111-111111111111',
  'curitiba', 'Casa Capa Trava', 'Centro', 'Rua da Capa', '10',
  '80010000', -25.43, -49.27, 4000, 'cnpj', '29292929000191', '4191999002',
  'approved', true, 'assets/images/venues/minos-cover.jpg'
);

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  latitude, longitude, status, is_partner, is_test, official_email,
  cover_image_path, logo_asset
) values (
  'aa411111-1111-4111-8111-111111111111',
  private.catalog_owner_id(),
  'curitiba', 'Casa Capa Adocao', 'Centro', 'Rua da Adocao', '20',
  -25.43, -49.27, 'approved', true, false, 'oficial@capa-adocao.example',
  'assets/images/venues/synapse-cover.jpg',
  'assets/demo/parceiros/synapse/logo.png'
);

begin;
select set_config('request.jwt.claim.sub', 'aa111111-1111-4111-8111-111111111111', true);
select set_config('request.jwt.claim.aal', 'aal1', true);

do $$
begin
  begin
    insert into public.venues (
      id, owner_id, city_id, name, neighborhood, street_address, address_number,
      postal_code, latitude, longitude, income_value, document_kind,
      document_number, phone, status, cover_image_path
    ) values (
      'aa511111-1111-4111-8111-111111111111',
      'aa111111-1111-4111-8111-111111111111',
      'curitiba', 'Casa Capa Insert', 'Centro', 'Rua Insert', '11',
      '80010000', -25.43, -49.27, 4000, 'cnpj', '29292929000190', '4191999003',
      'pending', 'assets/images/venues/ninja-cover.jpg'
    );
    raise exception 'INSERT de parceiro gravou asset de outra casa';
  exception
    when sqlstate '22023' then
      null;
  end;

  begin
    update public.venues
    set cover_image_path = 'assets/images/venues/ninja-cover.jpg'
    where id = 'aa311111-1111-4111-8111-111111111111';
    raise exception 'UPDATE de parceiro gravou asset de outra casa';
  exception
    when sqlstate '22023' then
      null;
  end;

  if (
    select cover_image_path
    from public.venues
    where id = 'aa311111-1111-4111-8111-111111111111'
  ) is distinct from 'assets/images/venues/minos-cover.jpg' then
    raise exception 'UPDATE bloqueado alterou a capa atual';
  end if;
end $$;

update public.venues
set cover_image_path = cover_image_path
where id = 'aa311111-1111-4111-8111-111111111111';

update public.venues
set cover_image_path = 'aa311111-1111-4111-8111-111111111111/cover.jpg'
where id = 'aa311111-1111-4111-8111-111111111111';

update public.venues
set cover_image_path = null
where id = 'aa311111-1111-4111-8111-111111111111';

do $$
declare
  v_cover text;
begin
  select cover_image_path into v_cover
  from public.venues
  where id = 'aa311111-1111-4111-8111-111111111111';
  if v_cover is not null then
    raise exception 'parceiro não conseguiu limpar a capa: %', v_cover;
  end if;
end $$;

update public.venues
set cover_image_path = 'aa311111-1111-4111-8111-111111111111/cover.jpg'
where id = 'aa311111-1111-4111-8111-111111111111';

do $$
declare
  v_cover text;
begin
  select cover_image_path into v_cover
  from public.venues
  where id = 'aa311111-1111-4111-8111-111111111111';
  if v_cover is distinct from 'aa311111-1111-4111-8111-111111111111/cover.jpg' then
    raise exception 'parceiro não gravou o caminho próprio: %', v_cover;
  end if;
end $$;
commit;

do $$
declare
  v_uid uuid := 'aa222222-2222-4222-8222-222222222222';
  v_house uuid := 'aa411111-1111-4111-8111-111111111111';
  v_code text;
  v_outcome text;
  v_cover text;
  v_owner uuid;
begin
  perform set_config('request.jwt.claim.sub', v_uid::text, true);
  perform set_config('request.jwt.claim.aal', 'aal1', true);
  v_code := private.issue_adopt_code(v_house, v_uid) ->> 'code';
  select result.outcome
    into v_outcome
  from public.adopt_precreated_venue(
    v_house, 'Casa Capa Adocao', 'curitiba', 'Centro', 'Rua da Adocao', '20',
    '80010000', '41988880009', '19000000000999', 8000, v_code
  ) as result;
  if v_outcome is distinct from 'adopted' then
    raise exception 'adoção da casa com capa falhou: %', v_outcome;
  end if;
  select owner_id, cover_image_path
    into v_owner, v_cover
  from public.venues
  where id = v_house;
  if v_owner is distinct from v_uid then
    raise exception 'adoção não passou o dono';
  end if;
  if v_cover is distinct from 'assets/images/venues/synapse-cover.jpg' then
    raise exception 'adoção não preservou cover_image_path: %', v_cover;
  end if;
end $$;
