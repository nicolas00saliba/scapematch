-- Fase 2 do bucket avatars e travas que dependem do app novo.
--
-- NÃO APLICAR antes de: (1) a Edge Function delete-account da main estar
-- publicada; (2) o app 1.0.2 (build 6) estar publicado nas duas lojas e a
-- maioria dos usuários ter atualizado; (3) supabase/ops/avatars_nome_aleatorio.ts
-- ter rodado com --apply e a varredura não mostrar nenhum */avatar.jpg.
-- Cada passo com o ok do Nícolas. Antes de aplicar, rodar de novo
-- supabase/ops/avatars_nome_aleatorio.ts --so-varrer (o 1.0.0/1.0.1 ainda
-- pode gravar avatar.jpg) e conferir que nenhum perfil usa avatar.jpg.
-- As migrations chegam ao remoto à mão (nenhum workflow aplica no merge);
-- aplicar com supabase db push, em transação, registrando 20270102120000.
--
-- O que muda:
-- 1. app_min_versions: Android e iOS exigem 1.0.2. O 1.0.0/1.0.1 ainda
--    gravam <uid>/avatar.jpg e selecionam groups.created_by sem login.
-- 2. avatar.jpg sai da constraint profiles_avatar_url_shape, do guard
--    private.profiles_guard e das policies de INSERT/UPDATE do bucket.
--    Só <uid>/<32 hex>.jpg.
-- 3. delete_my_account continua executável por authenticated (a Edge
--    Function delete-account chama a RPC com o JWT de quem exclui, e é
--    a RPC que confere auth.uid() e os bloqueios). Em vez de REVOKE, a
--    RPC registra a pasta em private.avatar_cleanup_queue; a Edge Function
--    marca como limpa depois de apagar, e o script de ops limpa o que
--    ficou (chamada direta pelo PostgREST).
-- 4. anon perde a leitura de groups.created_by: na tabela, por GRANT de
--    coluna; na view groups_with_counts, a coluna sai nula sem login.
--    O app 1.0.2 e o web da main não pedem mais a coluna; o criador chega
--    por group_members_public.is_creator. Logado continua lendo.

-- 1. Versão mínima.
update public.app_min_versions
set min_version = '1.0.2',
    updated_at = pg_catalog.now()
where platform in ('android', 'ios');

update public.app_min_versions
set store_url = 'https://apps.apple.com/br/app/escapematch/id6853685000'
where platform = 'ios'
  and store_url is null;

-- 2. Só o nome aleatório.
alter table public.profiles
  drop constraint if exists profiles_avatar_url_shape;

alter table public.profiles
  add constraint profiles_avatar_url_shape check (
    avatar_url is null
    or avatar_url ~ '^https://eujlhicairvksvmssruz\.supabase\.co/storage/v1/object/public/avatars/[0-9a-f-]{36}/[0-9a-f]{32}\.jpg(\?v=[0-9]{1,16})?$'
  );

comment on column public.profiles.avatar_url is
  'URL pública no host do projeto: avatars/<uid>/<32 hex aleatórios>.jpg, com ?v= opcional. Nula sem foto.';

create or replace function private.profiles_guard()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_shape text;
begin
  if tg_op = 'UPDATE' and auth.uid() is not null then
    new.pagbank_customer_id := old.pagbank_customer_id;
    if not (
      exists (
        select 1
        from public.admins admin_row
        where admin_row.user_id = auth.uid()
      )
      and coalesce(auth.jwt() ->> 'aal', '') = 'aal2'
    ) then
      new.suspended_at := old.suspended_at;
    end if;
  end if;
  if tg_op = 'UPDATE' and new.avatar_url is distinct from old.avatar_url then
    v_shape := '^https://eujlhicairvksvmssruz\.supabase\.co/storage/v1/object/public/avatars/'
      || old.id::text
      || '/[0-9a-f]{32}\.jpg(\?v=[0-9]{1,16})?$';
    if auth.uid() is null then
      -- Servidor (service role ou migração): só o formato do próprio perfil.
      if new.avatar_url is not null and new.avatar_url !~ v_shape then
        new.avatar_url := old.avatar_url;
      end if;
    elsif auth.uid() is distinct from old.id then
      new.avatar_url := old.avatar_url;
    elsif new.avatar_url is not null and new.avatar_url !~ v_shape then
      raise exception 'invalid avatar' using errcode = '22023';
    end if;
  end if;
  return new;
end;
$$;

drop policy if exists avatars_owner_insert on storage.objects;
create policy avatars_owner_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and array_length(storage.foldername(name), 1) = 1
    and storage.filename(name) ~ '^[0-9a-f]{32}\.jpg$'
  );

drop policy if exists avatars_owner_update on storage.objects;
create policy avatars_owner_update on storage.objects
  for update to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  )
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and array_length(storage.foldername(name), 1) = 1
    and storage.filename(name) ~ '^[0-9a-f]{32}\.jpg$'
  );

-- 3. Fila de limpeza da pasta de quem excluiu a conta.
create table if not exists private.avatar_cleanup_queue (
  user_id uuid primary key,
  queued_at timestamptz not null default pg_catalog.now(),
  cleaned_at timestamptz
);

comment on table private.avatar_cleanup_queue is
  'Pastas <uid>/ do bucket avatars a apagar depois de delete_my_account. cleaned_at nulo = pendente. Limpeza só com a service role (Edge Function delete-account e supabase/ops/avatars_nome_aleatorio.ts).';

alter table private.avatar_cleanup_queue enable row level security;
-- Sem policies: só a service role (que ignora RLS) e as funções SECURITY
-- DEFINER abaixo mexem na fila.

revoke all on table private.avatar_cleanup_queue from public, anon, authenticated;
grant select, insert, update on table private.avatar_cleanup_queue to service_role;

create or replace function private.queue_avatar_cleanup(p_user_id uuid)
returns void
language sql
volatile
security definer
set search_path = ''
as $$
  insert into private.avatar_cleanup_queue (user_id)
  values (p_user_id)
  on conflict (user_id) do update
    set queued_at = pg_catalog.now(),
        cleaned_at = null;
$$;

revoke all on function private.queue_avatar_cleanup(uuid) from public, anon, authenticated;

-- Só para a service role: pendentes e marcar como limpa.
create or replace function public.avatar_cleanup_pending(p_limit integer default 500)
returns table (user_id uuid, queued_at timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select q.user_id, q.queued_at
  from private.avatar_cleanup_queue q
  where q.cleaned_at is null
  order by q.queued_at, q.user_id
  limit greatest(1, least(coalesce(p_limit, 500), 1000));
$$;

create or replace function public.avatar_cleanup_done(p_user_id uuid)
returns void
language sql
volatile
security definer
set search_path = ''
as $$
  update private.avatar_cleanup_queue
  set cleaned_at = pg_catalog.now()
  where user_id = p_user_id
    and cleaned_at is null;
$$;

revoke all on function public.avatar_cleanup_pending(integer) from public, anon, authenticated;
revoke all on function public.avatar_cleanup_done(uuid) from public, anon, authenticated;
grant execute on function public.avatar_cleanup_pending(integer) to service_role;
grant execute on function public.avatar_cleanup_done(uuid) to service_role;

create or replace function public.delete_my_account(p_confirm text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_blockers text[];
  v_deleted timestamptz;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if p_confirm is distinct from 'EXCLUIR' then
    raise exception 'confirmacao_invalida' using errcode = '22023';
  end if;

  select p.deleted_at into v_deleted
  from public.profiles p
  where p.id = v_uid
  for update;
  if not found then
    raise exception 'conta nao encontrada' using errcode = 'P0002';
  end if;
  if v_deleted is not null then
    -- Conta excluída antes desta versão: a foto também sai na repetição.
    update public.profiles
    set avatar_url = null
    where id = v_uid
      and avatar_url is not null;
    perform private.queue_avatar_cleanup(v_uid);
    return pg_catalog.jsonb_build_object('ok', true, 'user_id', v_uid);
  end if;

  v_blockers := private.account_deletion_blockers(v_uid);
  if pg_catalog.cardinality(v_blockers) > 0 then
    raise exception 'account_blocked: %', pg_catalog.array_to_string(v_blockers, ',')
      using errcode = 'P0001';
  end if;

  update public.profiles
  set display_name = 'Conta excluída',
      birth_date = null,
      guardian_name = null,
      guardian_contact = null,
      guardian_consent_at = null,
      gender = null,
      escape_experience = null,
      play_language = null,
      play_style = null,
      cpf = null,
      phone = null,
      username = null,
      device_install_id = null,
      show_in_room_ranking = false,
      avatar_url = null,
      deleted_at = pg_catalog.now()
  where id = v_uid;

  update public.group_members
  set display_name = 'Conta excluída'
  where user_id = v_uid;
  update public.waitlist
  set display_name = 'Conta excluída'
  where user_id = v_uid;
  update public.room_reviews
  set comment = ''
  where author_id = v_uid;
  -- Ranking de tempo: o nome sai e a linha deixa de ser pública.
  update public.room_time_members
  set label = 'Conta excluída',
      published = false
  where user_id = v_uid;
  update public.room_time_audit
  set before_state = private.scrub_time_members(before_state, v_uid),
      after_state = private.scrub_time_members(after_state, v_uid)
  where before_state::text like '%' || v_uid::text || '%'
     or after_state::text like '%' || v_uid::text || '%';

  delete from public.saved_cards where user_id = v_uid;
  delete from public.friendships
  where requester_id = v_uid or addressee_id = v_uid;
  delete from public.friend_invites where owner_id = v_uid;
  delete from public.crew_members where user_id = v_uid;
  delete from public.app_notices where user_id = v_uid;
  delete from public.venue_staff where user_id = v_uid;
  delete from public.profile_cpf_audit where user_id = v_uid;

  -- A pasta <uid>/ no bucket sai na Edge Function delete-account. Quem
  -- chama esta RPC direto (PostgREST) deixa o arquivo; a fila guarda o
  -- pedido até a limpeza com a service role.
  perform private.queue_avatar_cleanup(v_uid);

  return pg_catalog.jsonb_build_object('ok', true, 'user_id', v_uid);
end;
$$;

revoke all on function public.delete_my_account(text) from public, anon;
grant execute on function public.delete_my_account(text) to authenticated;

-- 4. anon sem groups.created_by.
-- groups_with_counts é security_invoker: a view inteira exige do anon o
-- SELECT em toda coluna de groups que ela cita. Por isso a view passa a
-- pegar o criador por public.group_visible_creator (SECURITY DEFINER), que
-- devolve nulo sem login e, logado, só para grupo que a pessoa vê (mesma
-- regra da policy groups_select). Assim o app 1.0.0/1.0.1 sem login, que
-- ainda pede created_by na view, recebe nulo em vez de erro, e a tabela
-- groups pode perder a coluna para o anon.
create or replace function public.group_visible_creator(p_group_id uuid)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select g.created_by
  from public.groups g
  where g.id = p_group_id
    and (select auth.uid()) is not null
    and (
      private.venue_is_visible(g.venue_id)
      or g.created_by = (select auth.uid())
      or private.is_group_member(g.id)
    );
$$;

comment on function public.group_visible_creator(uuid) is
  'Criador do grupo para quem está logado e vê o grupo (regra da policy groups_select). Nulo sem login. Usada pela view groups_with_counts.';

revoke all on function public.group_visible_creator(uuid) from public;
grant execute on function public.group_visible_creator(uuid) to anon, authenticated, service_role;

create or replace view public.groups_with_counts
with (security_invoker = true) as
SELECT id,
    city_id,
    venue_id,
    room_id,
    session_id,
    starts_at,
    total_spots,
    minimum_spots,
    price_cents,
    price_mode,
    note,
    cancel_window_minutes,
    public.group_visible_creator(id) AS created_by,
    created_at,
    cancelled_at,
    cancel_reason,
    closed_at,
    closes_at,
    confirmed_at,
    public.group_visible_filled_spots(id) AS filled_spots,
    public.group_visible_confirmed_count(id) AS confirmed_count,
    entry_min_age,
    entry_max_age,
    entry_genders,
    entry_experiences,
    entry_languages,
    entry_play_styles
   FROM public.groups g;

-- Tabela: anon recebe de volta todas as colunas menos created_by. Coluna
-- nova em groups não entra sozinha para anon: quem criar dá o GRANT dela.
do $$
declare
  v_cols text;
begin
  select pg_catalog.string_agg(pg_catalog.quote_ident(a.attname), ', ' order by a.attnum)
  into v_cols
  from pg_catalog.pg_attribute a
  where a.attrelid = 'public.groups'::regclass
    and a.attnum > 0
    and not a.attisdropped
    and a.attname <> 'created_by';
  revoke select on table public.groups from anon;
  execute pg_catalog.format('grant select (%s) on table public.groups to anon', v_cols);
  -- bot_readonly: mesma regra (P2-5). As auditorias leem groups por colunas
  -- nomeadas ou pela view; select * em groups passa a dar 42501.
  if exists (select 1 from pg_roles where rolname = 'bot_readonly')
    and has_table_privilege('bot_readonly', 'public.groups', 'select')
  then
    revoke select on table public.groups from bot_readonly;
    execute pg_catalog.format('grant select (%s) on table public.groups to bot_readonly', v_cols);
  end if;
end
$$;

do $$
begin
  if exists (select 1 from pg_roles where rolname = 'bot_readonly') then
    revoke all on table private.avatar_cleanup_queue from bot_readonly;
    revoke all on function private.queue_avatar_cleanup(uuid) from bot_readonly;
    revoke all on function public.avatar_cleanup_pending(integer) from bot_readonly;
    revoke all on function public.avatar_cleanup_done(uuid) from bot_readonly;
    revoke all on function public.delete_my_account(text) from bot_readonly;
    -- group_visible_creator devolve nulo sem auth.uid(); o bot_readonly
    -- precisa do EXECUTE para continuar lendo groups_with_counts.
    grant execute on function public.group_visible_creator(uuid) to bot_readonly;
  end if;
end
$$;
