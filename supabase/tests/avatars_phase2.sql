-- Passo d da fase 2: versão mínima 1.0.2 e avatar.jpg recusado.
-- supabase/migrations/20270102130000_avatars_phase2_legacy_off.sql
-- Desfaz tudo no fim.

\set ON_ERROR_STOP on

begin;

-- Versão mínima: 1.0.2 nas duas lojas; iOS ganha o link da App Store.
do $$
begin
  if (select count(*) from public.app_min_versions where min_version = '1.0.2') <> 2 then
    raise exception 'app_min_versions fora de 1.0.2';
  end if;
  if (select store_url from public.app_min_versions where platform = 'ios') is null then
    raise exception 'iOS sem store_url';
  end if;
end $$;

set local role anon;
do $$
begin
  if (select min_version from public.app_min_versions where platform = 'android') <> '1.0.2' then
    raise exception 'anon não lê a versão mínima';
  end if;
end $$;
reset role;

insert into auth.users (id, email, raw_user_meta_data) values
  ('a2a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1', 'fase2-foto@example.com', '{"display_name":"Fase Dois"}'),
  ('a2b2b2b2-b2b2-42b2-82b2-b2b2b2b2b2b2', 'fase2-outra@example.com', '{"display_name":"Fase Outra"}');

-- Storage: só <uid>/<32 hex>.jpg; avatar.jpg é recusado.
select set_config('request.jwt.claim.sub', 'a2a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1', true);
set local role authenticated;
insert into storage.objects (bucket_id, name) values
  ('avatars', 'a2a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1/0123456789abcdef0123456789abcdef.jpg');

do $$
declare
  v_bad text;
begin
  foreach v_bad in array array[
    'a2a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1/avatar.jpg',
    'a2a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1/foto.jpg',
    'a2a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1/0123456789ABCDEF0123456789ABCDEF.jpg',
    'a2b2b2b2-b2b2-42b2-82b2-b2b2b2b2b2b2/0123456789abcdef0123456789abcdef.jpg'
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

-- Perfil: o dono grava o nome aleatório; avatar.jpg dá 22023.
update public.profiles
set avatar_url = 'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/a2a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1/0123456789abcdef0123456789abcdef.jpg'
where id = 'a2a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1';

do $$
begin
  begin
    update public.profiles
    set avatar_url = 'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/a2a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1/avatar.jpg?v=3'
    where id = 'a2a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1';
    raise exception 'avatar.jpg passou no guard';
  exception
    when sqlstate '22023' then
      null;
  end;
end $$;
reset role;

-- Servidor (sem auth.uid()): avatar.jpg é ignorado, o valor fica.
select set_config('request.jwt.claim.sub', '', true);
update public.profiles
set avatar_url = 'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/a2a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1/avatar.jpg'
where id = 'a2a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1';
do $$
begin
  if (select avatar_url from public.profiles where id = 'a2a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1')
    is distinct from 'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/a2a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1/0123456789abcdef0123456789abcdef.jpg'
  then
    raise exception 'servidor gravou avatar.jpg';
  end if;
end $$;

-- Constraint: sem o guard, avatar.jpg ainda é recusado.
alter table public.profiles disable trigger user;
do $$
begin
  begin
    update public.profiles
    set avatar_url = 'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/a2a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1/avatar.jpg'
    where id = 'a2a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1';
    raise exception 'constraint aceitou avatar.jpg';
  exception
    when check_violation then
      null;
  end;
end $$;
alter table public.profiles enable trigger user;

rollback;
