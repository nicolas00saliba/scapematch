-- Fecha a leitura de public.group_members.
--
-- Achado: a policy group_members_select valia para o papel public e
-- liberava qualquer grupo em que private.group_is_readable(group_id)
-- fosse verdadeiro. Casa aprovada deixa o grupo legível, então um
-- visitante sem login, só com a chave pública, lia user_id, display_name,
-- payment_status, refund_status, refund_reason, invited_by e o avatar.
-- A tabela continua em supabase_realtime: com RLS, o evento só sai para
-- quem a policy autoriza.
--
-- Não aplicar em produção sem o ok do Nícolas.

-- Quem pode ler a linha inteira: membro, criador, dono da casa ou admin.
-- SECURITY DEFINER evita recursão com groups_select, que chama
-- private.is_group_member.
create or replace function private.group_members_are_readable(gid uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select
    (select auth.uid()) is not null
    and (
      private.is_admin()
      or private.is_group_member(gid)
      or exists (
        select 1
        from public.groups g
        where g.id = gid
          and (
            g.created_by = (select auth.uid())
            or private.owns_venue(g.venue_id)
          )
      )
    );
$$;

comment on function private.group_members_are_readable(uuid) is
  'Membro, criador, dono da casa do grupo ou admin. Exige login.';

revoke all on function private.group_members_are_readable(uuid) from public;
grant execute on function private.group_members_are_readable(uuid)
  to authenticated, service_role;

drop policy if exists group_members_select on public.group_members;
create policy group_members_select on public.group_members
  for select
  to authenticated
  using (
    (user_id = (select auth.uid()))
    or private.group_members_are_readable(group_id)
  );

revoke select on table public.group_members from public, anon;

do $$
begin
  if exists (select 1 from pg_roles where rolname = 'bot_readonly') then
    revoke all on table public.group_members from bot_readonly;
  end if;
end
$$;

grant select on table public.group_members to authenticated, service_role;

-- Contagem pública. groups_with_counts é security_invoker: a subquery
-- antiga em group_members passaria a devolver zero, ou a falhar, para
-- quem não lê a tabela. Estas funções devolvem só o número, e só se o
-- grupo for visível para quem consulta.
create or replace function private.group_visible_to_caller(p_group_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.groups g
    where g.id = p_group_id
      and (
        private.venue_is_visible(g.venue_id)
        or g.created_by = (select auth.uid())
        or private.is_group_member(g.id)
        or private.owns_venue(g.venue_id)
        or private.is_admin()
      )
  );
$$;

revoke all on function private.group_visible_to_caller(uuid) from public;
grant execute on function private.group_visible_to_caller(uuid)
  to anon, authenticated, service_role;

create or replace function public.group_visible_filled_spots(p_group_id uuid)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when private.group_visible_to_caller(p_group_id)
      then private.group_filled_spots(p_group_id)
    else 0
  end;
$$;

create or replace function public.group_visible_confirmed_count(p_group_id uuid)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when private.group_visible_to_caller(p_group_id) then (
      select count(*)::integer
      from public.group_members m
      where m.group_id = p_group_id
        and m.attendance = 'confirmed'
    )
    else 0
  end;
$$;

comment on function public.group_visible_filled_spots(uuid) is
  'Vagas ocupadas de um grupo visível. Não devolve quem sentou nem o pagamento.';
comment on function public.group_visible_confirmed_count(uuid) is
  'Presenças confirmadas de um grupo visível. Só a contagem.';

revoke all on function public.group_visible_filled_spots(uuid)
  from public;
revoke all on function public.group_visible_confirmed_count(uuid)
  from public;
grant execute on function public.group_visible_filled_spots(uuid)
  to anon, authenticated, service_role;
grant execute on function public.group_visible_confirmed_count(uuid)
  to anon, authenticated, service_role;

create or replace view public.groups_with_counts
with (security_invoker = true) as
select
  g.id,
  g.city_id,
  g.venue_id,
  g.room_id,
  g.session_id,
  g.starts_at,
  g.total_spots,
  g.minimum_spots,
  g.price_cents,
  g.price_mode,
  g.note,
  g.cancel_window_minutes,
  g.created_by,
  g.created_at,
  g.cancelled_at,
  g.cancel_reason,
  g.closed_at,
  g.closes_at,
  g.confirmed_at,
  public.group_visible_filled_spots(g.id) as filled_spots,
  public.group_visible_confirmed_count(g.id) as confirmed_count,
  g.entry_min_age,
  g.entry_max_age,
  g.entry_genders,
  g.entry_experiences,
  g.entry_languages,
  g.entry_play_styles
from public.groups g;

grant select on public.groups_with_counts to anon, authenticated, service_role;

-- A grade pública conta vagas pagas. Continua invoker: o catálogo
-- já é legível. A contagem sai da função, sem SELECT em group_members.
create or replace function public.venue_open_slots(p_venue_id uuid)
returns table (
  session_id uuid,
  room_id uuid,
  room_name text,
  starts_at timestamptz,
  day date,
  starts_hm text,
  near_start boolean,
  group_id uuid,
  spots_left integer
)
language sql
stable
security invoker
set search_path = ''
as $$
  select
    s.id,
    r.id,
    r.name,
    s.starts_at,
    (s.starts_at at time zone public.app_time_zone())::date,
    pg_catalog.to_char(
      s.starts_at at time zone public.app_time_zone(),
      'HH24:MI'
    ),
    s.starts_at <= pg_catalog.now() + interval '1 hour',
    open_group.id,
    case
      when open_group.id is null then null
      else open_group.total_spots - open_group.paid_spots
    end
  from public.room_sessions s
  join public.rooms r on r.id = s.room_id
  left join lateral (
    select
      g.id,
      g.total_spots,
      public.group_visible_filled_spots(g.id) as paid_spots
    from public.groups g
    where g.cancelled_at is null
      and (
        g.session_id = s.id
        or (g.room_id = s.room_id and g.starts_at = s.starts_at)
      )
    limit 1
  ) open_group on true
  where r.venue_id = p_venue_id
    and s.cancelled_at is null
    and s.starts_at is not null
    and s.starts_at > pg_catalog.now()
    and (
      open_group.id is null
      or open_group.paid_spots < open_group.total_spots
    )
  order by 3, s.starts_at;
$$;

revoke all on function public.venue_open_slots(uuid) from public;
grant execute on function public.venue_open_slots(uuid)
  to anon, authenticated, service_role;

-- Vitrine, convite e lista deslogada: só nome e avatar de quem ocupa
-- cadeira em grupo visível. Sem user_id, pagamento, reembolso ou invited_by.
-- A view não é security_invoker: o dono lê group_members e o WHERE
-- repete a visibilidade do grupo.
drop view if exists public.group_members_public;
create view public.group_members_public
with (security_barrier = true) as
select
  m.group_id,
  m.display_name,
  m.profile_avatar_url as avatar
from public.group_members m
where m.attendance <> 'cancelled'
  and exists (
    select 1
    from public.groups g
    where g.id = m.group_id
      and (
        private.venue_is_visible(g.venue_id)
        or g.created_by = (select auth.uid())
        or private.is_group_member(g.id)
      )
  );

comment on view public.group_members_public is
  'Quem vai, para vitrine e convite. Só group_id, display_name e avatar.';

revoke all on table public.group_members_public
  from public, anon, authenticated;
grant select on table public.group_members_public
  to anon, authenticated, service_role;

-- Reforço: estas views são só leitura.
revoke insert, update, delete, truncate
  on table public.groups_with_counts
  from anon, authenticated;
revoke insert, update, delete, truncate
  on table public.venues_vitrine
  from anon, authenticated;
revoke insert, update, delete, truncate
  on table public.cities_with_active_venues
  from anon, authenticated;

-- A view da chave da subconta passa a respeitar o RLS de quem consulta.
-- Continua sem SELECT para anon e authenticated.
alter view public.venue_provider_keys set (security_invoker = true);
revoke all on table public.venue_provider_keys from public, anon, authenticated;
