-- Menores de idade não aparecem por inteiro para quem não é do grupo.
--
-- group_members_public é SECURITY DEFINER e o anon executa. Ela devolvia
-- nome e foto de todos os membros de grupos de casas visíveis, sem olhar a
-- idade. Desde o #408 a conta vale a partir de 13 anos, então jogadores de
-- 13 a 17 anos apareciam para qualquer visitante (LGPD art. 14 e ECA).
--
-- Regra desta migration, igual nas três funções:
-- * Nome completo e foto só saem quando o membro é adulto
--   (private.is_adult(birth_date)) ou quando quem chama tem vínculo:
--   o próprio membro, membro do mesmo grupo, criador do grupo, dono da
--   casa ou admin em aal2 (nas listas de amigos e turmas, a amizade
--   aceita ou a turma aceita pelos dois fazem esse papel).
-- * birth_date nula conta como menor enquanto a data não for informada.
--   Convidado sem conta (user_id nulo) e conta sem perfil também.
-- * Fora disso, o nome sai como "Primeiro I." (primeiro nome e inicial do
--   último sobrenome) ou "Jogador", e a foto sai nula.
--
-- Assinaturas e colunas de retorno não mudam. Não aplicar em produção sem
-- o ok do Nícolas.

create or replace function private.masked_player_name(p_raw text)
returns text
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_parts text[];
  v_first text;
  v_last text;
begin
  v_parts := pg_catalog.regexp_split_to_array(
    pg_catalog.btrim(coalesce(p_raw, '')),
    '\s+'
  );
  v_first := pg_catalog.left(coalesce(v_parts[1], ''), 24);
  if v_first = '' or pg_catalog.strpos(coalesce(p_raw, ''), '@') > 0 then
    return 'Jogador';
  end if;
  if pg_catalog.array_length(v_parts, 1) < 2 then
    return v_first;
  end if;
  v_last := v_parts[pg_catalog.array_length(v_parts, 1)];
  return v_first || ' ' || pg_catalog.upper(pg_catalog.left(v_last, 1)) || '.';
end;
$$;

comment on function private.masked_player_name(text) is
  'Nome de menor para quem não tem vínculo: primeiro nome e inicial do último sobrenome com ponto ("Ana S."), só o primeiro nome quando não há sobrenome, ou "Jogador" quando vazio ou com @.';

revoke all on function private.masked_player_name(text)
  from public, anon, authenticated;
grant execute on function private.masked_player_name(text) to service_role;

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
    case
      when shown.full_identity then m.display_name
      else private.masked_player_name(m.display_name)
    end as display_name,
    case
      when shown.full_identity then m.profile_avatar_url
      else null
    end as avatar,
    m.is_creator,
    (m.attendance = 'confirmed') as confirmed
  from public.group_members m
  join public.groups g on g.id = m.group_id
  left join public.profiles p on p.id = m.user_id
  cross join lateral (
    select (
      coalesce(private.is_adult(p.birth_date), false)
      or (m.user_id is not null and m.user_id = (select auth.uid()))
      or private.is_group_member(g.id)
      or g.created_by = (select auth.uid())
      or private.owns_venue(g.venue_id)
      or private.is_admin_aal2()
    ) as full_identity
  ) shown
  where p_group_ids is not null
    and m.group_id = any (p_group_ids)
    and m.attendance <> 'cancelled'
    and (
      private.venue_is_visible(g.venue_id)
      or g.created_by = (select auth.uid())
      or private.is_group_member(g.id)
    )
  order by m.joined_at, m.id;
$$;

comment on function public.group_members_public(uuid[]) is
  'Roster público: group_id, display_name, avatar, is_creator e confirmed. Sem user_id, pagamento, reembolso ou invited_by. Ordem: joined_at, id. Menor de 18 anos, birth_date nula (tratada como menor até ser informada), convidado sem conta ou conta sem perfil saem com nome mascarado ("Ana S." ou "Jogador") e avatar nulo, exceto para o próprio membro, membro do grupo, criador do grupo, dono da casa e admin em aal2.';

revoke all on function public.group_members_public(uuid[]) from public;
grant execute on function public.group_members_public(uuid[])
  to anon, authenticated, service_role;

-- Pedido de amizade pendente ou bloqueado não é vínculo: quem mandou o
-- pedido a um menor vê só o nome mascarado, sem foto, até ele aceitar.
create or replace function public.list_my_friends()
returns table (
  friendship_id uuid,
  user_id uuid,
  username text,
  display_name text,
  status text,
  incoming boolean,
  avatar_url text
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    f.id,
    p.id,
    p.username,
    case
      when f.status = 'accepted' or coalesce(private.is_adult(p.birth_date), false)
        then p.display_name
      else private.masked_player_name(p.display_name)
    end,
    f.status,
    f.addressee_id = auth.uid(),
    case
      when f.status = 'accepted' or coalesce(private.is_adult(p.birth_date), false)
        then p.avatar_url
      else null
    end
  from public.friendships f
  join public.profiles p
    on p.id = case
      when f.requester_id = auth.uid() then f.addressee_id
      else f.requester_id
    end
  where auth.uid() is not null
    and (f.requester_id = auth.uid() or f.addressee_id = auth.uid())
    and (f.status <> 'blocked' or f.blocked_by = auth.uid());
$$;

comment on function public.list_my_friends() is
  'Amigos e pedidos da conta. Menor de 18 anos ou birth_date nula (tratada como menor) só sai com nome completo e foto quando a amizade foi aceita; antes disso, nome mascarado e avatar nulo.';

revoke all on function public.list_my_friends() from public, anon, authenticated;
grant execute on function public.list_my_friends() to authenticated, service_role;

-- Convidado que ainda não entrou na turma não é vínculo: vê o menor
-- mascarado, a não ser que já seja amigo aceito dele.
create or replace function public.list_my_crews()
returns table (
  crew_id uuid,
  crew_name text,
  photo_path text,
  created_by uuid,
  my_status text,
  member_id uuid,
  member_name text,
  member_username text,
  member_status text,
  member_avatar_url text
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    c.id,
    c.name,
    c.photo_path,
    c.created_by,
    mine.status,
    m.user_id,
    case
      when shown.full_identity then p.display_name
      else private.masked_player_name(p.display_name)
    end,
    p.username,
    m.status,
    case when shown.full_identity then p.avatar_url else null end
  from public.crews c
  join public.crew_members mine
    on mine.crew_id = c.id
   and mine.user_id = auth.uid()
   and mine.status in ('invited', 'accepted')
  join public.crew_members m
    on m.crew_id = c.id
   and m.status <> 'left'
  join public.profiles p on p.id = m.user_id
  cross join lateral (
    select (
      coalesce(private.is_adult(p.birth_date), false)
      or m.user_id = auth.uid()
      or (mine.status = 'accepted' and m.status = 'accepted')
      or private.users_are_friends(auth.uid(), m.user_id)
    ) as full_identity
  ) shown
  where auth.uid() is not null
    and c.deleted_at is null;
$$;

comment on function public.list_my_crews() is
  'Turmas da conta. Menor de 18 anos ou birth_date nula (tratada como menor) só sai com nome completo e foto para quem está na turma aceita junto com ele ou é amigo aceito; convite pendente vê nome mascarado e avatar nulo.';

revoke all on function public.list_my_crews() from public, anon, authenticated;
grant execute on function public.list_my_crews() to authenticated, service_role;

do $$
begin
  if exists (select 1 from pg_roles where rolname = 'bot_readonly') then
    revoke all on function public.group_members_public(uuid[]) from bot_readonly;
    revoke all on function public.list_my_friends() from bot_readonly;
    revoke all on function public.list_my_crews() from bot_readonly;
    revoke all on function private.masked_player_name(text) from bot_readonly;
  end if;
end
$$;
