-- Admin só lê pagamento e reembolso de group_members com sessão aal2.
-- A função private.group_members_are_readable ainda chamava private.is_admin(),
-- então um admin em aal1 lia a linha inteira dos membros.
-- Não aplicar em produção sem o ok do Nícolas.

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
      private.is_admin_aal2()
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
  'Membro, criador, dono da casa do grupo ou admin com sessão aal2. Exige login.';

revoke all on function private.group_members_are_readable(uuid) from public;
grant execute on function private.group_members_are_readable(uuid)
  to authenticated, service_role;

do $$
begin
  if exists (select 1 from pg_roles where rolname = 'bot_readonly') then
    revoke all on function private.group_members_are_readable(uuid)
      from bot_readonly;
  end if;
end
$$;
