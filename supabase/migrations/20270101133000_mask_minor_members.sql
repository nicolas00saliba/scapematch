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
--   último sobrenome) ou "Jogador", e a foto sai nula. Nas listas de amigos
--   e turmas, username e user_id também saem nulos.
-- * Membro que cancelou (attendance = 'cancelled') não conta como vínculo:
--   private.is_active_group_member entra na isenção e em
--   private.group_members_are_readable (policy group_members_select).
-- * authenticated perde o SELECT direto em friendships e crew_members, e
--   crews só mostra a linha a membro aceito; o app só usa as funções. list_my_crews esconde também o
--   created_by do criador menor sem vínculo.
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
  v_clean text;
  v_parts text[];
  v_first text;
  v_last text;
begin
  if pg_catalog.strpos(coalesce(p_raw, ''), '@') > 0 then
    return 'Jogador';
  end if;
  -- 1. Controles (\n, \t...) e invisíveis (zero width, bidi, U+034F,
  --    U+115F, seletores de variação, braille vazio, BOM, tags) viram
  --    espaço, para não colar duas palavras.
  v_clean := pg_catalog.regexp_replace(
    coalesce(p_raw, ''),
    '[\u0001-\u001F\u007F-\u009F\u00AD\u034F\u061C\u115F\u1160\u17B4\u17B5\u180B-\u180F\u200B-\u200F\u202A-\u202E\u2060-\u206F\u2800\u3164\uFE00-\uFE0F\uFEFF\uFFA0\U000E0000-\U000E007F]',
    ' ',
    'g'
  );
  -- 2. NFKC: largura cheia, ligaduras, espaços de compatibilidade e
  --    acento combinado viram a forma comum.
  v_clean := pg_catalog.normalize(v_clean, 'NFKC');
  -- 3. Tudo o que não é letra, marca ou espaço vira separador: dígitos,
  --    pontuação ASCII (/ | + \ ~ , : . _ -), Latin-1 (· × ÷), pontuação
  --    geral e símbolos (’ • setas, emoji), CJK, uso privado. Faixas
  --    explícitas, sem depender do locale do banco.
  v_clean := pg_catalog.regexp_replace(
    v_clean,
    '[\u0001-\u0040\u005B-\u0060\u007B-\u00BF\u00D7\u00F7\u02C2-\u02C5\u02D2-\u02DF\u037E\u0387\u055A-\u055F\u0589\u05BE\u05C0\u05C3\u05F3\u05F4\u060C\u061B\u061F\u066A-\u066D\u06D4\u0964\u0965\u0E3F\u1680\u2000-\u2BFF\u2E00-\u2E7F\u3000-\u3004\u3008-\u3020\u3030\u303D-\u303F\uE000-\uF8FF\uFD3E\uFD3F\uFE10-\uFE19\uFE30-\uFE6F\uFF01-\uFF20\uFF3B-\uFF40\uFF5B-\uFF65\uFFE0-\uFFFF\U0001D000-\U0001D24F\U0001F000-\U0001FBFF\U000F0000-\U0010FFFF]+',
    ' ',
    'g'
  );
  v_parts := pg_catalog.regexp_split_to_array(pg_catalog.btrim(v_clean), ' +');
  v_first := pg_catalog.left(coalesce(v_parts[1], ''), 24);
  if v_first = '' then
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
  'Nome de menor para quem não tem vínculo: primeiro nome e inicial do último sobrenome com ponto ("Ana S."), só o primeiro nome quando não há sobrenome, ou "Jogador" quando vazio ou com @. Antes de dividir: controles e invisíveis viram espaço, aplica NFKC e todo caractere que não é letra, marca ou espaço vira separador.';

revoke all on function private.masked_player_name(text)
  from public, anon, authenticated;
grant execute on function private.masked_player_name(text) to service_role;

-- Membro que cancelou não é mais vínculo. private.is_group_member não
-- olha attendance e continua igual para quem já a usa.
create or replace function private.is_active_group_member(gid uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.group_members m
    where m.group_id = gid
      and m.user_id = (select auth.uid())
      and m.attendance <> 'cancelled'
  );
$$;

comment on function private.is_active_group_member(uuid) is
  'Quem chama ocupa o grupo (attendance diferente de cancelled). Para vínculo de leitura de membros.';

revoke all on function private.is_active_group_member(uuid) from public;
grant execute on function private.is_active_group_member(uuid)
  to anon, authenticated, service_role;

-- A policy group_members_select usa esta função. Igual à do
-- 20261231120000, só trocando is_group_member por is_active_group_member:
-- quem cancelou segue lendo a própria linha pela policy (user_id), mas não
-- as dos outros.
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
      or private.is_active_group_member(gid)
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
  'Membro ativo (não cancelado), criador, dono da casa do grupo ou admin com sessão aal2. Exige login.';

revoke all on function private.group_members_are_readable(uuid) from public;
grant execute on function private.group_members_are_readable(uuid)
  to authenticated, service_role;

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
      or private.is_active_group_member(g.id)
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
    case
      when f.status in ('accepted', 'blocked')
        or coalesce(private.is_adult(p.birth_date), false)
        then p.id
      else null
    end,
    case
      when f.status = 'accepted' or coalesce(private.is_adult(p.birth_date), false)
        then p.username
      else null
    end,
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
  'Amigos e pedidos da conta. Menor de 18 anos ou birth_date nula (tratada como menor) só sai com nome completo e foto quando a amizade foi aceita; antes disso, nome mascarado, avatar e username nulos, e user_id nulo (exceto em quem a própria conta bloqueou, porque o desbloqueio usa o id que ela já tinha).';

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
    case when creator.full_identity then c.created_by else null end,
    mine.status,
    case when shown.full_identity then m.user_id else null end,
    case
      when shown.full_identity then p.display_name
      else private.masked_player_name(p.display_name)
    end,
    case when shown.full_identity then p.username else null end,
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
  left join public.profiles cp on cp.id = c.created_by
  left join public.crew_members cm
    on cm.crew_id = c.id
   and cm.user_id = c.created_by
  cross join lateral (
    select (
      coalesce(private.is_adult(cp.birth_date), false)
      or c.created_by = auth.uid()
      or (mine.status = 'accepted' and cm.status = 'accepted')
      or private.users_are_friends(auth.uid(), c.created_by)
    ) as full_identity
  ) creator
  where auth.uid() is not null
    and c.deleted_at is null;
$$;

comment on function public.list_my_crews() is
  'Turmas da conta. Menor de 18 anos ou birth_date nula (tratada como menor) só sai com nome completo e foto para quem está na turma aceita junto com ele ou é amigo aceito; convite pendente vê nome mascarado e member_id, username e avatar nulos. created_by sai nulo quando o criador é menor sem esse vínculo.';

revoke all on function public.list_my_crews() from public, anon, authenticated;
grant execute on function public.list_my_crews() to authenticated, service_role;

-- Sem leitura direta das tabelas sociais. Um estranho com pedido pendente
-- lia addressee_id em friendships, e um convidado de turma lia os user_id
-- de crew_members e o created_by de crews, inclusive de menores. Todo
-- acesso do app passa pelas funções SECURITY DEFINER (list_my_friends,
-- list_my_crews, request_friend_*, respond_*, create_crew, leave_crew,
-- delete_crew, block_user, unblock_user, remove_friend, *_with_party,
-- export_my_data, delete_my_account). Nenhuma tela, Edge Function, site ou
-- policy lê friendships nem crew_members como authenticated. As policies
-- delas ficam, sem efeito enquanto não houver GRANT.
revoke select on table public.friendships from authenticated;
revoke select on table public.crew_members from authenticated;

-- crews continua com SELECT (tests/private_usage.sql confere que uma policy
-- com função private segue legível), mas só para membro aceito. Convidado
-- deixa de ver a linha e o created_by; o nome chega por list_my_crews.
create or replace function private.is_accepted_crew_member(p_crew_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.crew_members
    where crew_id = p_crew_id
      and user_id = (select auth.uid())
      and status = 'accepted'
  );
$$;

comment on function private.is_accepted_crew_member(uuid) is
  'Quem chama aceitou a turma. Convidado não conta. Usada pela policy crews_select.';

revoke all on function private.is_accepted_crew_member(uuid) from public, anon;
grant execute on function private.is_accepted_crew_member(uuid) to authenticated;

drop policy if exists crews_select on public.crews;
create policy crews_select on public.crews
  for select to authenticated
  using (
    deleted_at is null
    and private.is_accepted_crew_member(id)
  );

do $$
begin
  if exists (select 1 from pg_roles where rolname = 'bot_readonly') then
    revoke all on function public.group_members_public(uuid[]) from bot_readonly;
    revoke all on function public.list_my_friends() from bot_readonly;
    revoke all on function public.list_my_crews() from bot_readonly;
    revoke all on function private.masked_player_name(text) from bot_readonly;
    revoke all on function private.is_active_group_member(uuid) from bot_readonly;
    revoke all on function private.group_members_are_readable(uuid) from bot_readonly;
    revoke all on table public.friendships from bot_readonly;
    revoke all on table public.crew_members from bot_readonly;
    revoke all on table public.crews from bot_readonly;
    revoke all on function private.is_accepted_crew_member(uuid) from bot_readonly;
  end if;
end
$$;
