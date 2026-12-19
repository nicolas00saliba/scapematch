-- Capa da casa: coluna, CHECK, vitrine, bucket e políticas.
-- supabase/migrations/20261219220000_venue_covers.sql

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
