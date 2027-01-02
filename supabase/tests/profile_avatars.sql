-- Bucket avatars, formato da URL e dono da foto.
-- supabase/migrations/20261217235300_20261217220000_profile_avatars.sql
-- supabase/migrations/20261220112939_20261219210000_profile_avatar_grants.sql

\set ON_ERROR_STOP on

begin;

do $$
declare
  v_public boolean;
  v_limit bigint;
  v_mimes text[];
  v_policies integer;
begin
  select public, file_size_limit, allowed_mime_types
    into v_public, v_limit, v_mimes
  from storage.buckets
  where id = 'avatars';
  if v_public is not true or v_limit is distinct from 5242880 then
    raise exception 'bucket avatars fora do combinado: public=% limite=%', v_public, v_limit;
  end if;
  if not ('image/jpeg' = any (v_mimes) and 'image/png' = any (v_mimes) and 'image/webp' = any (v_mimes)) then
    raise exception 'bucket avatars sem os tipos jpeg, png e webp: %', v_mimes;
  end if;

  if exists (
    select 1
    from pg_policies
    where schemaname = 'storage'
      and tablename = 'objects'
      and policyname = 'avatars_public_read'
  ) or exists (
    select 1
    from pg_policies
    where schemaname = 'storage'
      and tablename = 'objects'
      and cmd = 'SELECT'
      and 'anon' = any (roles)
      and coalesce(qual, '') ilike '%avatars%'
  ) then
    raise exception 'anon ainda lista o bucket avatars';
  end if;

  select count(*) into v_policies
  from pg_policies
  where schemaname = 'storage'
    and tablename = 'objects'
    and policyname in (
      'avatars_owner_select',
      'avatars_owner_insert',
      'avatars_owner_update',
      'avatars_owner_delete'
    );
  if v_policies <> 4 then
    raise exception 'faltam políticas do dono no bucket avatars: %', v_policies;
  end if;

  -- supabase/migrations/20261220112939_20261219210000_profile_avatar_grants.sql
  if not has_column_privilege('authenticated', 'public.profiles', 'avatar_url', 'select')
     or not has_column_privilege('authenticated', 'public.profiles', 'avatar_url', 'update') then
    raise exception 'authenticated não lê nem grava profiles.avatar_url';
  end if;
  if has_column_privilege('anon', 'public.profiles', 'avatar_url', 'select')
     or has_column_privilege('anon', 'public.profiles', 'avatar_url', 'update') then
    raise exception 'anon ganhou acesso a profiles.avatar_url';
  end if;

  if not exists (
    select 1
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname in ('list_my_friends', 'list_my_crews')
      and p.prosecdef
      and 'search_path=""' = any (coalesce(p.proconfig, array[]::text[]))
    having count(*) = 2
  ) then
    raise exception 'list_my_friends ou list_my_crews sem search_path vazio';
  end if;

  if exists (
    select 1
    from pg_attribute a
    join pg_class c on c.oid = a.attrelid
    join pg_proc p on p.prorettype = c.reltype
    where p.oid = 'public.room_public_reviews(uuid, integer, integer)'::regprocedure
      and a.attnum > 0
      and not a.attisdropped
      and a.attname in ('avatar_url', 'author_id', 'user_id')
  ) or pg_get_functiondef(
    'public.room_public_reviews(uuid, integer, integer)'::regprocedure
  ) ilike '%avatar_url%' then
    raise exception 'room_public_reviews ainda devolve a foto ou o id';
  end if;

  if not exists (
    select 1
    from pg_policies
    where schemaname = 'storage'
      and tablename = 'objects'
      and policyname = 'avatars_owner_insert'
      and with_check like '%foldername%'
      and with_check like '%auth.uid()%'
  ) then
    raise exception 'insert de avatar não exige a pasta do dono';
  end if;
end;
$$;

insert into auth.users (id, email, raw_user_meta_data)
values (
  'a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1',
  'foto@example.com',
  '{"display_name":"Foto"}'
)
on conflict (id) do nothing;

update public.profiles
set avatar_url = null
where id = 'a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1';

select set_config('request.jwt.claim.sub', 'a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1', true);

do $$
declare
  v_bad text;
begin
  foreach v_bad in array array[
    'https://evil.test/foto.jpg',
    'https://servidor-dela.com/storage/v1/object/public/avatars/a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1/fedcba9876543210fedcba9876543210.jpg?v=1',
    'https://eujlhicairvksvmssruz.supabase.co.evil.test/storage/v1/object/public/avatars/a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1/fedcba9876543210fedcba9876543210.jpg',
    'http://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1/fedcba9876543210fedcba9876543210.jpg'
  ] loop
    begin
      update public.profiles
      set avatar_url = v_bad
      where id = 'a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1';
      raise exception 'domínio externo passou: %', v_bad;
    exception
      when sqlstate '22023' then
        null;
    end;
  end loop;
end;
$$;

update public.profiles
set avatar_url = 'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1/fedcba9876543210fedcba9876543210.jpg?v=1'
where id = 'a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1';

do $$
begin
  update public.profiles
  set avatar_url = 'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/fedcba9876543210fedcba9876543210.jpg?v=1'
  where id = 'a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1';
  raise exception 'foto de outra pasta passou';
exception
  when sqlstate '22023' then
    null;
end;
$$;

select set_config('request.jwt.claim.sub', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', true);

update public.profiles
set avatar_url = 'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/fedcba9876543210fedcba9876543210.jpg'
where id = 'a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1';

do $$
declare
  v_url text;
  v_review text;
begin
  select avatar_url into v_url
  from public.profiles
  where id = 'a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1';
  if v_url is distinct from 'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1/fedcba9876543210fedcba9876543210.jpg?v=1' then
    raise exception 'outra conta alterou a foto: %', v_url;
  end if;

  select coalesce(string_agg(row_to_json(review)::text, ''), '')
    into v_review
  from public.room_public_reviews(
    '00000000-0000-0000-0000-000000000000',
    20,
    0
  ) as review;
  if v_review like '%a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1%'
    or v_review ilike '%avatar%'
  then
    raise exception 'avaliação pública vazou identidade: %', v_review;
  end if;
end;
$$;

rollback;
