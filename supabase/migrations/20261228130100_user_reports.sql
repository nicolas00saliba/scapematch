-- Denúncia de jogador e bloqueio na entrada do grupo.
-- A denúncia fica em public.user_reports. Autor e alvo não leem a linha.
-- A fila do admin exige aal2, via private.admin_require().
-- O bloqueio continua em public.block_user. Esta migration só impede
-- a pessoa bloqueada de sentar ou entrar na espera de um grupo em que
-- quem bloqueou (ou quem foi bloqueado) ainda está.
-- Não aplicar no projeto remoto neste PR.
-- Não mexe em 20261217180000_passport_enabled.sql.

-- reporter_id e target_id ficam sem chave para auth.users.
-- A exclusão suave mantém a linha do Auth; a exclusão dura apagaria o
-- login. Nos dois casos a denúncia e o texto continuam, só com os ids,
-- para a moderação com aal2. Sem a chave, apagar auth.users não falha
-- e não apaga nem altera a denúncia.
create table public.user_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null,
  target_id uuid not null,
  group_id uuid not null references public.groups (id),
  reason text not null,
  created_at timestamptz not null default pg_catalog.now(),
  constraint user_reports_reason_len
    check (char_length(btrim(reason)) between 1 and 280),
  constraint user_reports_not_self
    check (reporter_id <> target_id),
  constraint user_reports_once_per_group
    unique (reporter_id, target_id, group_id)
);

comment on table public.user_reports is
  'Denúncia de um jogador contra outro no mesmo grupo. Autor e alvo não leem. A fila é do admin com aal2. A exclusão da conta não apaga nem altera a denúncia.';

comment on column public.user_reports.reporter_id is
  'Id de quem denunciou. Continua depois da exclusão da conta, sem nome nem contato.';

comment on column public.user_reports.target_id is
  'Id de quem foi denunciado. Continua depois da exclusão da conta, sem nome nem contato.';

create index user_reports_created_idx
  on public.user_reports (created_at desc);

create index user_reports_reporter_created_idx
  on public.user_reports (reporter_id, created_at desc);

alter table public.user_reports enable row level security;

revoke all on table public.user_reports
  from public, anon, authenticated, service_role, bot_readonly;

create table public.user_report_attempts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default pg_catalog.now()
);

comment on table public.user_report_attempts is
  'Tentativas de denúncia, só para o limite por hora. Sem leitura pela API.';

create index user_report_attempts_user_time
  on public.user_report_attempts (user_id, created_at desc);

alter table public.user_report_attempts enable row level security;

revoke all on table public.user_report_attempts
  from public, anon, authenticated, service_role, bot_readonly;

-- Admin com aal2 lê a fila. Autor e alvo não têm policy de SELECT.
create policy user_reports_admin_aal2_read
  on public.user_reports
  for select
  to authenticated
  using (private.is_admin_aal2());

create or replace function public.report_user(
  p_target uuid,
  p_group_id uuid,
  p_reason text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_reason text;
  v_attempts integer;
  v_id uuid;
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if p_target is null or p_group_id is null or p_target = v_user then
    raise exception 'invalid report' using errcode = '22023';
  end if;

  v_reason := btrim(coalesce(p_reason, ''));
  if char_length(v_reason) < 1 or char_length(v_reason) > 280 then
    raise exception 'invalid reason' using errcode = '22023';
  end if;

  if not exists (select 1 from public.profiles where id = p_target) then
    raise exception 'user not found' using errcode = 'P0002';
  end if;
  if not exists (select 1 from public.groups where id = p_group_id) then
    raise exception 'group not found' using errcode = 'P0002';
  end if;

  if not exists (
    select 1
    from public.group_members member
    where member.group_id = p_group_id
      and member.user_id = v_user
      and member.attendance <> 'cancelled'
  ) or not exists (
    select 1
    from public.group_members member
    where member.group_id = p_group_id
      and member.user_id = p_target
      and member.attendance <> 'cancelled'
  ) then
    raise exception 'not in group' using errcode = '42501';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtext('user_report'),
    pg_catalog.hashtext(v_user::text)
  );

  delete from public.user_report_attempts
  where user_id = v_user
    and created_at <= pg_catalog.now() - interval '1 hour';

  insert into public.user_report_attempts (user_id)
  values (v_user);

  select count(*)::integer into v_attempts
  from public.user_report_attempts
  where user_id = v_user;
  if v_attempts > 10 then
    raise exception 'too many reports' using errcode = 'P0001';
  end if;

  begin
    insert into public.user_reports (reporter_id, target_id, group_id, reason)
    values (v_user, p_target, p_group_id, v_reason)
    returning id into v_id;
  exception
    when unique_violation then
      raise exception 'duplicate report' using errcode = '23505';
  end;

  return v_id;
end;
$$;

comment on function public.report_user(uuid, uuid, text) is
  'Grava a denúncia de auth.uid() contra outro jogador do mesmo grupo. Motivo de 1 a 280 caracteres. Recusa duplicata e excesso de pedidos.';

revoke all on function public.report_user(uuid, uuid, text)
  from public, anon, authenticated, service_role, bot_readonly;
grant execute on function public.report_user(uuid, uuid, text)
  to authenticated, service_role;

create or replace function public.admin_list_user_reports()
returns table (
  id uuid,
  reporter_id uuid,
  target_id uuid,
  group_id uuid,
  reason text,
  created_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform private.admin_require();
  return query
  select
    report.id,
    report.reporter_id,
    report.target_id,
    report.group_id,
    report.reason,
    report.created_at
  from public.user_reports report
  order by report.created_at desc;
end;
$$;

comment on function public.admin_list_user_reports() is
  'Fila de denúncias. Só admin com aal2.';

revoke all on function public.admin_list_user_reports()
  from public, anon, authenticated, service_role, bot_readonly;
grant execute on function public.admin_list_user_reports()
  to authenticated, service_role;

create or replace function private.group_has_block(p_group_id uuid, p_user uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.group_members seated
    join public.friendships friendship
      on friendship.status = 'blocked'
     and (
       (friendship.requester_id = seated.user_id and friendship.addressee_id = p_user)
       or (friendship.addressee_id = seated.user_id and friendship.requester_id = p_user)
     )
    where seated.group_id = p_group_id
      and seated.attendance <> 'cancelled'
      and seated.user_id is not null
      and seated.user_id <> p_user
  );
$$;

revoke all on function private.group_has_block(uuid, uuid)
  from public, anon, authenticated, service_role, bot_readonly;

create or replace function private.reject_blocked_group_peer()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.user_id is null then
    return new;
  end if;
  if tg_table_name = 'group_members' then
    if new.attendance = 'cancelled' then
      return new;
    end if;
  end if;
  if private.group_has_block(new.group_id, new.user_id) then
    raise exception 'blocked' using errcode = 'P0001';
  end if;
  return new;
end;
$$;

revoke all on function private.reject_blocked_group_peer()
  from public, anon, authenticated, service_role, bot_readonly;

drop trigger if exists members_reject_blocked on public.group_members;
create trigger members_reject_blocked
  before insert on public.group_members
  for each row execute function private.reject_blocked_group_peer();

drop trigger if exists waitlist_reject_blocked on public.waitlist;
create trigger waitlist_reject_blocked
  before insert on public.waitlist
  for each row execute function private.reject_blocked_group_peer();
