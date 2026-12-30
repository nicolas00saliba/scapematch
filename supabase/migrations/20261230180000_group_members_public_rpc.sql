-- Troca a view pública de group_members por uma função.
-- A view não era security_invoker e o advisor marca security_definer_view.
-- A função é SECURITY DEFINER, search_path vazio, e devolve só o roster
-- público. Não aplicar em produção sem o ok do Nícolas.

drop view if exists public.group_members_public;

create or replace function public.group_members_public(p_group_ids uuid[])
returns table (
  group_id uuid,
  display_name text,
  avatar text,
  is_creator boolean,
  confirmed boolean
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    m.group_id,
    m.display_name,
    m.profile_avatar_url as avatar,
    m.is_creator,
    (m.attendance = 'confirmed') as confirmed
  from public.group_members m
  where p_group_ids is not null
    and m.group_id = any (p_group_ids)
    and m.attendance <> 'cancelled'
    and exists (
      select 1
      from public.groups g
      where g.id = m.group_id
        and (
          private.venue_is_visible(g.venue_id)
          or g.created_by = (select auth.uid())
          or private.is_group_member(g.id)
        )
    )
  order by m.joined_at, m.id;
$$;

comment on function public.group_members_public(uuid[]) is
  'Roster público: group_id, display_name, avatar, is_creator e confirmed. Sem user_id, pagamento, reembolso ou invited_by. Ordem: joined_at, id.';

revoke all on function public.group_members_public(uuid[]) from public;
grant execute on function public.group_members_public(uuid[])
  to anon, authenticated, service_role;

do $$
begin
  if exists (select 1 from pg_roles where rolname = 'bot_readonly') then
    revoke all on function public.group_members_public(uuid[]) from bot_readonly;
  end if;
end
$$;
