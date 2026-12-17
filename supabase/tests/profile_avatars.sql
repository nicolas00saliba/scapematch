-- Bucket avatars, formato da URL e dono da foto.
-- supabase/migrations/20261217220000_profile_avatars.sql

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

  select count(*) into v_policies
  from pg_policies
  where schemaname = 'storage'
    and tablename = 'objects'
    and policyname in (
      'avatars_public_read',
      'avatars_owner_insert',
      'avatars_owner_update',
      'avatars_owner_delete'
    );
  if v_policies <> 4 then
    raise exception 'faltam políticas do bucket avatars: %', v_policies;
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
begin
  update public.profiles
  set avatar_url = 'https://evil.test/foto.jpg'
  where id = 'a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1';
  raise exception 'URL fora do bucket passou';
exception
  when sqlstate '22023' then
    null;
end;
$$;

update public.profiles
set avatar_url = 'https://projeto.supabase.co/storage/v1/object/public/avatars/a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1/avatar.jpg?v=1'
where id = 'a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1';

do $$
begin
  update public.profiles
  set avatar_url = 'https://projeto.supabase.co/storage/v1/object/public/avatars/bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/avatar.jpg?v=1'
  where id = 'a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1';
  raise exception 'foto de outra pasta passou';
exception
  when sqlstate '22023' then
    null;
end;
$$;

select set_config('request.jwt.claim.sub', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', true);

update public.profiles
set avatar_url = 'https://projeto.supabase.co/storage/v1/object/public/avatars/bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/avatar.jpg'
where id = 'a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1';

do $$
declare
  v_url text;
begin
  select avatar_url into v_url
  from public.profiles
  where id = 'a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1';
  if v_url is distinct from 'https://projeto.supabase.co/storage/v1/object/public/avatars/a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1/avatar.jpg?v=1' then
    raise exception 'outra conta alterou a foto: %', v_url;
  end if;
end;
$$;

rollback;
