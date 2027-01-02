-- Fase 2 do bucket avatars, versão mínima, fila de limpeza e
-- groups.created_by sem anon.
-- supabase/migrations/20270102120000_avatars_phase2.sql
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

-- RPC delete_my_account: continua do authenticated (a Edge Function chama
-- com o JWT de quem exclui) e registra a pasta na fila de limpeza.
do $$
begin
  if not has_function_privilege('authenticated', 'public.delete_my_account(text)', 'execute')
    or has_function_privilege('anon', 'public.delete_my_account(text)', 'execute')
    or has_function_privilege('authenticated', 'public.avatar_cleanup_pending(integer)', 'execute')
    or has_function_privilege('authenticated', 'public.avatar_cleanup_done(uuid)', 'execute')
    or has_function_privilege('anon', 'public.avatar_cleanup_pending(integer)', 'execute')
    or has_function_privilege('authenticated', 'private.queue_avatar_cleanup(uuid)', 'execute')
    or has_table_privilege('authenticated', 'private.avatar_cleanup_queue', 'select')
    or not has_function_privilege('service_role', 'public.avatar_cleanup_pending(integer)', 'execute')
    or not has_function_privilege('service_role', 'public.avatar_cleanup_done(uuid)', 'execute')
  then
    raise exception 'privilégios da exclusão e da fila errados';
  end if;
  if has_table_privilege('bot_readonly', 'private.avatar_cleanup_queue', 'select')
    or has_function_privilege('bot_readonly', 'public.avatar_cleanup_pending(integer)', 'execute')
    or has_function_privilege('bot_readonly', 'public.avatar_cleanup_done(uuid)', 'execute')
    or has_function_privilege('bot_readonly', 'public.delete_my_account(text)', 'execute')
  then
    raise exception 'bot_readonly ficou com acesso à fila ou à exclusão';
  end if;
end $$;

select set_config('request.jwt.claim.sub', 'a2a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1', true);
set local role authenticated;
select public.delete_my_account('EXCLUIR');
do $$
begin
  begin
    perform * from public.avatar_cleanup_pending(10);
    raise exception 'authenticated leu a fila';
  exception
    when insufficient_privilege then
      null;
  end;
end $$;
reset role;

set local role service_role;
do $$
begin
  if not exists (select 1 from public.avatar_cleanup_pending(10)
      where user_id = 'a2a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1')
  then
    raise exception 'exclusão não entrou na fila';
  end if;
  perform public.avatar_cleanup_done('a2a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1');
  if exists (select 1 from public.avatar_cleanup_pending(10)
      where user_id = 'a2a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1')
  then
    raise exception 'avatar_cleanup_done não tirou da fila';
  end if;
end $$;
reset role;

do $$
begin
  if (select avatar_url from public.profiles where id = 'a2a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1') is not null then
    raise exception 'exclusão deixou avatar_url';
  end if;
end $$;

-- Repetir a exclusão volta a pedir a limpeza.
select set_config('request.jwt.claim.sub', 'a2a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1', true);
set local role authenticated;
select public.delete_my_account('EXCLUIR');
reset role;
do $$
begin
  if (select cleaned_at from private.avatar_cleanup_queue where user_id = 'a2a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1') is not null then
    raise exception 'repetição da exclusão não reabriu a limpeza';
  end if;
end $$;

-- groups.created_by: anon não lê, nem na tabela nem na view; as outras
-- colunas (as que o app 1.0.2 pede) continuam.
select set_config('request.jwt.claim.sub', '', true);
insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status
) values (
  'a2c3c3c3-c3c3-43c3-83c3-c3c3c3c3c3c3', 'a2b2b2b2-b2b2-42b2-82b2-b2b2b2b2b2b2', 'curitiba', 'Casa Fase Dois',
  'Centro', 'Rua das Flores', '32', '80010000', -25.43, -49.27, 5000,
  'cnpj', '91827364000103', '41988887403', 'approved'
);
insert into public.rooms (
  id, venue_id, name, theme, capacity, minimum_players, duration_minutes,
  difficulty, price_cents
) values (
  'a2d4d4d4-d4d4-44d4-84d4-d4d4d4d4d4d4', 'a2c3c3c3-c3c3-43c3-83c3-c3c3c3c3c3c3',
  'Sala Fase Dois', '', 6, 2, 60, 'medium', 8000
);
insert into public.groups (
  id, city_id, venue_id, room_id, starts_at, total_spots, minimum_spots,
  price_cents, created_by
) values (
  'a2e5e5e5-e5e5-45e5-85e5-e5e5e5e5e5e5', 'curitiba',
  'a2c3c3c3-c3c3-43c3-83c3-c3c3c3c3c3c3', 'a2d4d4d4-d4d4-44d4-84d4-d4d4d4d4d4d4',
  '2026-10-01 18:00:00+00', 6, 2, 8000, 'a2b2b2b2-b2b2-42b2-82b2-b2b2b2b2b2b2'
);

set local role anon;
do $$
declare
  v_rel text;
begin
  v_rel := 'groups';
  begin
    perform created_by from public.groups;
    raise exception 'anon leu groups.created_by';
  exception
    when insufficient_privilege then
      null;
  end;
  begin
    perform * from public.groups;
    raise exception 'anon leu groups com *';
  exception
    when insufficient_privilege then
      null;
  end;
  -- View: o app 1.0.0/1.0.1 sem login ainda pede created_by; vem nulo.
  if (select count(*) from public.groups_with_counts
      where id = 'a2e5e5e5-e5e5-45e5-85e5-e5e5e5e5e5e5' and created_by is null) <> 1
  then
    raise exception 'view: anon não recebeu created_by nulo';
  end if;
  perform * from public.groups_with_counts;
  -- Colunas do app 1.0.2 (groupColumns sem created_by).
  if (select count(*) from (
      select id, city_id, venue_id, room_id, session_id, starts_at, total_spots,
        minimum_spots, price_cents, note, cancel_window_minutes,
        cancelled_at, cancel_reason, confirmed_at, closed_at, closes_at,
        filled_spots, confirmed_count, entry_min_age, entry_max_age,
        entry_genders, entry_experiences, entry_languages, entry_play_styles
      from public.groups_with_counts
      where id = 'a2e5e5e5-e5e5-45e5-85e5-e5e5e5e5e5e5') v) <> 1
  then
    raise exception 'anon perdeu o grupo visível na vitrine';
  end if;
  if (select count(*) from public.group_members_public(array['a2e5e5e5-e5e5-45e5-85e5-e5e5e5e5e5e5'::uuid])) < 0 then
    raise exception 'group_members_public falhou';
  end if;
end $$;
reset role;

-- Logado continua lendo created_by (criador, Parceiro); outra conta também,
-- porque o grupo é visível.
select set_config('request.jwt.claim.sub', 'a2b2b2b2-b2b2-42b2-82b2-b2b2b2b2b2b2', true);
set local role authenticated;
do $$
begin
  if (select created_by from public.groups_with_counts
      where id = 'a2e5e5e5-e5e5-45e5-85e5-e5e5e5e5e5e5') is distinct from 'a2b2b2b2-b2b2-42b2-82b2-b2b2b2b2b2b2'
  then
    raise exception 'criador perdeu created_by';
  end if;
end $$;
reset role;
select set_config('request.jwt.claim.sub', 'a2a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1', true);
set local role authenticated;
do $$
begin
  if (select created_by from public.groups_with_counts
      where id = 'a2e5e5e5-e5e5-45e5-85e5-e5e5e5e5e5e5') is distinct from 'a2b2b2b2-b2b2-42b2-82b2-b2b2b2b2b2b2'
  then
    raise exception 'logado perdeu created_by de grupo visível';
  end if;
end $$;
reset role;

-- bot_readonly: sem groups.created_by na tabela; a view segue legível,
-- com created_by nulo (group_visible_creator sem auth.uid()).
select set_config('request.jwt.claim.sub', '', true);
set local role bot_readonly;
do $$
begin
  begin
    perform created_by from public.groups;
    raise exception 'bot_readonly leu groups.created_by';
  exception
    when insufficient_privilege then
      null;
  end;
  perform id, starts_at from public.groups;
  if (select count(*) from public.groups_with_counts
      where id = 'a2e5e5e5-e5e5-45e5-85e5-e5e5e5e5e5e5' and created_by is null) <> 1
  then
    raise exception 'bot_readonly: view sem o grupo ou com created_by';
  end if;
end $$;
reset role;

-- Fila com RLS ligada e sem policies.
do $$
begin
  if not (select relrowsecurity from pg_class where oid = 'private.avatar_cleanup_queue'::regclass) then
    raise exception 'fila sem RLS';
  end if;
  if exists (select 1 from pg_policies where schemaname = 'private' and tablename = 'avatar_cleanup_queue') then
    raise exception 'fila ganhou policy';
  end if;
end $$;

rollback;
