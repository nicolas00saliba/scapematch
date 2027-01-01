-- Nome de objeto aleatório no bucket avatars.
-- supabase/migrations/20270101160000_avatars_random_object_names.sql
-- Desfaz tudo no fim.

\set ON_ERROR_STOP on

begin;

insert into auth.users (id, email, raw_user_meta_data) values
  ('9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1', 'foto-aleatoria@example.com', '{"display_name":"Foto Aleatoria"}'),
  ('9f2b2b2b-b2b2-42b2-82b2-b2b2b2b2b2b2', 'foto-outra@example.com', '{"display_name":"Foto Outra"}');

-- Storage: o dono sobe <uid>/<32 hex>.jpg ou o legado avatar.jpg.
select set_config('request.jwt.claim.sub', '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1', true);
set local role authenticated;

insert into storage.objects (bucket_id, name) values
  ('avatars', '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/0123456789abcdef0123456789abcdef.jpg'),
  ('avatars', '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/avatar.jpg');

do $$
declare
  v_bad text;
begin
  foreach v_bad in array array[
    '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/foto.jpg',
    '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/0123456789ABCDEF0123456789ABCDEF.jpg',
    '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/123456789abcdef0123456789abcdef.jpg',
    '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/0123456789abcdef0123456789abcdef.png',
    '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/sub/0123456789abcdef0123456789abcdef.jpg',
    '9f2b2b2b-b2b2-42b2-82b2-b2b2b2b2b2b2/0123456789abcdef0123456789abcdef.jpg'
  ] loop
    begin
      insert into storage.objects (bucket_id, name) values ('avatars', v_bad);
      raise exception 'objeto fora do formato passou: %', v_bad;
    exception
      when insufficient_privilege then
        null;
    end;
  end loop;
end $$;

-- Perfil: o dono grava o formato novo e o legado, só na própria pasta.
update public.profiles
set avatar_url = 'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/0123456789abcdef0123456789abcdef.jpg'
where id = '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1';

update public.profiles
set avatar_url = 'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/avatar.jpg?v=3'
where id = '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1';

do $$
declare
  v_bad text;
begin
  foreach v_bad in array array[
    'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9f2b2b2b-b2b2-42b2-82b2-b2b2b2b2b2b2/0123456789abcdef0123456789abcdef.jpg',
    'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/123456789abcdef0123456789abcdef.jpg',
    'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/0123456789ABCDEF0123456789ABCDEF.jpg',
    'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/foto.jpg',
    'https://evil.test/9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/0123456789abcdef0123456789abcdef.jpg'
  ] loop
    begin
      update public.profiles set avatar_url = v_bad where id = '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1';
      raise exception 'avatar_url fora do formato passou: %', v_bad;
    exception
      when sqlstate '22023' then
        null;
    end;
  end loop;
end $$;

-- Outra conta não troca a foto de ninguém (o guard devolve o valor antigo).
select set_config('request.jwt.claim.sub', '9f2b2b2b-b2b2-42b2-82b2-b2b2b2b2b2b2', true);
update public.profiles
set avatar_url = 'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/ffffffffffffffffffffffffffffffff.jpg'
where id = '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1';
reset role;

do $$
begin
  if (select avatar_url from public.profiles where id = '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1')
    is distinct from 'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/avatar.jpg?v=3'
  then
    raise exception 'outra conta trocou a foto: %',
      (select avatar_url from public.profiles where id = '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1');
  end if;
end $$;

-- Servidor (sem auth.uid()): migra para o formato novo do próprio perfil.
select set_config('request.jwt.claim.sub', '', true);
update public.profiles
set avatar_url = 'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/0123456789abcdef0123456789abcdef.jpg'
where id = '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1';
-- Pasta de outra conta é ignorada.
update public.profiles
set avatar_url = 'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9f2b2b2b-b2b2-42b2-82b2-b2b2b2b2b2b2/0123456789abcdef0123456789abcdef.jpg'
where id = '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1';

do $$
begin
  if (select avatar_url from public.profiles where id = '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1')
    is distinct from 'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/0123456789abcdef0123456789abcdef.jpg'
  then
    raise exception 'servidor: %',
      (select avatar_url from public.profiles where id = '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1');
  end if;
end $$;

rollback;
