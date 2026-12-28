-- Limites por hora, no servidor, para criar grupo, criar equipe, pedir
-- amizade e usar código de indicação. A tabela segue o corte de
-- checkin_redeem_attempts: a tentativa entra antes do resultado, a
-- janela é de uma hora e a linha velha sai na chamada seguinte.
--
-- Uma função que chama outra não conta duas vezes: o teto fica só na
-- função que grava. Chamadas simultâneas esperam a trava do mesmo jogador.
-- Código de indicação inválido devolve status e a tentativa permanece.
-- Não aplicar no projeto remoto neste PR.

create table public.player_action_attempts (
  actor_id uuid not null,
  action text not null,
  attempted_at timestamptz not null default pg_catalog.now(),
  constraint player_action_attempts_action_ok check (
    action in (
      'create_group',
      'create_crew',
      'friend_request',
      'referral_claim',
      'venue_referral_claim'
    )
  )
);

comment on table public.player_action_attempts is
  'Tentativas de criar grupo, criar equipe, pedir amizade e usar código de indicação. Corta abuso por hora.';

create index player_action_attempts_by_actor
  on public.player_action_attempts (actor_id, action, attempted_at desc);

alter table public.player_action_attempts enable row level security;

revoke all on table public.player_action_attempts
  from public, anon, authenticated, service_role, bot_readonly;

create or replace function private.try_claim_player_action(
  p_action text,
  p_limit integer
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_recent integer;
begin
  if v_uid is null or p_action is null or p_limit is null or p_limit < 1 then
    return true;
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtext('player_action_rate'),
    pg_catalog.hashtext(v_uid::text || ':' || p_action)
  );

  delete from public.player_action_attempts
  where actor_id = v_uid
    and action = p_action
    and attempted_at <= pg_catalog.now() - interval '1 hour';

  select count(*)::integer into v_recent
  from public.player_action_attempts
  where actor_id = v_uid
    and action = p_action
    and attempted_at > pg_catalog.now() - interval '1 hour';

  if v_recent >= p_limit then
    return false;
  end if;

  insert into public.player_action_attempts (actor_id, action)
  values (v_uid, p_action);

  return true;
end;
$$;

create or replace function private.claim_player_action(
  p_action text,
  p_limit integer,
  p_message text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not private.try_claim_player_action(p_action, p_limit) then
    raise exception '%', p_message using errcode = 'P0001';
  end if;
end;
$$;

revoke all on function private.try_claim_player_action(text, integer)
  from public, anon, authenticated, service_role, bot_readonly;
revoke all on function private.claim_player_action(text, integer, text)
  from public, anon, authenticated, service_role, bot_readonly;

create or replace function public.create_group(
  p_session_id uuid,
  p_total_spots integer,
  p_note text,
  p_minimum_spots integer
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_session public.room_sessions%rowtype;
  v_room public.rooms%rowtype;
  v_venue public.venues%rowtype;
  v_name text;
  v_note text;
  v_group_id uuid;
  v_closes timestamptz;
  v_minimum integer;
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;

  perform private.claim_player_action(
    'create_group',
    10,
    'Você atingiu o limite de grupos desta hora. Tente de novo mais tarde.'
  );

  select * into v_session
  from public.room_sessions
  where id = p_session_id
  for update;
  if not found or v_session.cancelled_at is not null or v_session.starts_at is null then
    raise sqlstate 'PT404' using message = 'unknown session';
  end if;

  select * into v_room from public.rooms where id = v_session.room_id;
  if not found then
    raise sqlstate 'PT404' using message = 'unknown session';
  end if;
  select * into v_venue from public.venues where id = v_room.venue_id;
  if v_venue.status <> 'approved' then
    raise exception 'venue not approved' using errcode = '42501';
  end if;

  v_minimum := coalesce(p_minimum_spots, p_total_spots);
  if v_minimum < v_room.minimum_players or p_total_spots < v_room.minimum_players then
    raise exception 'below room minimum' using errcode = '22023';
  end if;
  if v_minimum > v_room.capacity or p_total_spots > v_room.capacity then
    raise exception 'exceeds room capacity' using errcode = '22023';
  end if;
  if p_total_spots < v_minimum then
    raise exception 'below room minimum' using errcode = '22023';
  end if;
  if v_session.starts_at <= pg_catalog.now() then
    raise exception 'session started' using errcode = 'P0001';
  end if;
  if private.user_has_overlap(v_user, v_session.starts_at, v_room.duration_minutes, null::uuid) then
    raise exception 'overlaps' using errcode = 'P0001';
  end if;

  v_name := private.profile_display_name(v_user);
  if v_name is null then
    raise exception 'display name required' using errcode = '22023';
  end if;
  v_note := trim(coalesce(p_note, ''));
  if char_length(v_note) > 280 then
    raise exception 'note too long' using errcode = '22023';
  end if;

  if v_session.starts_at - interval '24 hours' > pg_catalog.now() then
    v_closes := v_session.starts_at - interval '24 hours';
  elsif v_session.starts_at - interval '1 hour' > pg_catalog.now() then
    v_closes := v_session.starts_at - interval '1 hour';
  else
    v_closes := v_session.starts_at;
  end if;

  insert into public.groups (
    city_id, venue_id, room_id, session_id, starts_at,
    total_spots, minimum_spots, price_cents, price_mode,
    note, cancel_window_minutes, created_by, closes_at
  ) values (
    v_venue.city_id, v_venue.id, v_room.id, v_session.id, v_session.starts_at,
    p_total_spots, v_minimum, v_room.price_cents, v_room.price_mode,
    v_note, v_room.cancel_window_minutes, v_user, v_closes
  )
  returning id into v_group_id;

  insert into public.group_members (
    group_id, user_id, display_name, is_creator, payment_status
  ) values (
    v_group_id, v_user, v_name, true, 'pending'
  );

  return v_group_id;
exception
  when unique_violation then
    raise exception 'duplicate session' using errcode = '23505';
end;
$$;

create or replace function public.create_group(
  p_session_id uuid,
  p_total_spots integer,
  p_note text default ''
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
begin
  return public.create_group(p_session_id, p_total_spots, p_note, p_total_spots);
end;
$$;

create or replace function public.create_group(
  p_session_id uuid,
  p_total_spots integer,
  p_note text,
  p_minimum_spots integer,
  p_entry_rules jsonb
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  v_id := public.create_group(p_session_id, p_total_spots, p_note, p_minimum_spots);
  if p_entry_rules is not null and p_entry_rules <> '{}'::jsonb then
    perform public.set_group_entry_rules(v_id, p_entry_rules);
    perform private.assert_seated_match_entry(v_id);
  end if;
  return v_id;
end;
$$;

create or replace function public.create_group_with_party(
  p_session_id uuid,
  p_open_spots integer,
  p_note text,
  p_companion_ids uuid[],
  p_minimum_spots integer
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_session public.room_sessions%rowtype;
  v_room public.rooms%rowtype;
  v_total integer;
  v_group_id uuid;
  v_person uuid;
  v_name text;
  v_count integer;
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if p_open_spots is null or p_open_spots < 1 then
    raise exception 'open spot required' using errcode = '22023';
  end if;
  if p_companion_ids is null or cardinality(p_companion_ids) = 0 then
    raise exception 'party empty' using errcode = '22023';
  end if;
  if cardinality(p_companion_ids) > 11 then
    raise exception 'party too large' using errcode = '22023';
  end if;
  select count(distinct id) into v_count from unnest(p_companion_ids) as t(id);
  if v_count <> cardinality(p_companion_ids) or v_user = any (p_companion_ids) then
    raise exception 'invalid companion' using errcode = '22023';
  end if;
  if exists (
    select 1
    from public.friendships blocked
    where blocked.status = 'blocked'
      and blocked.requester_id = any (array[v_user] || p_companion_ids)
      and blocked.addressee_id = any (array[v_user] || p_companion_ids)
  ) then
    raise exception 'companion unavailable' using errcode = 'P0001';
  end if;

  select * into v_session
  from public.room_sessions
  where id = p_session_id
  for update;
  if not found or v_session.cancelled_at is not null or v_session.starts_at is null then
    raise sqlstate 'PT404' using message = 'unknown session';
  end if;
  select * into v_room from public.rooms where id = v_session.room_id;

  foreach v_person in array p_companion_ids loop
    if not exists (
      select 1
      from public.crew_members leader
      join public.crews crew
        on crew.id = leader.crew_id
       and crew.deleted_at is null
      join public.crew_members mate
        on mate.crew_id = leader.crew_id
       and mate.user_id = v_person
       and mate.status = 'accepted'
      where leader.user_id = v_user
        and leader.status = 'accepted'
    ) then
      raise exception 'not crew mate' using errcode = '42501';
    end if;
    if private.user_has_overlap(
      v_person, v_session.starts_at, v_room.duration_minutes, null::uuid
    ) then
      raise exception 'companion unavailable' using errcode = 'P0001';
    end if;
  end loop;

  v_total := 1 + cardinality(p_companion_ids) + p_open_spots;
  v_group_id := public.create_group(
    p_session_id,
    v_total,
    p_note,
    coalesce(p_minimum_spots, v_total)
  );

  foreach v_person in array p_companion_ids loop
    v_name := private.profile_display_name(v_person);
    if v_name is null then
      raise exception 'display name required' using errcode = '22023';
    end if;
    insert into public.group_members (
      group_id, user_id, display_name, is_creator, payment_status
    ) values (
      v_group_id, v_person, v_name, false, 'pending'
    );
    perform private.post_app_notice(
      v_person,
      'party_seat',
      'Vaga reservada',
      'Você entrou num grupo com a sua turma. Pague a sua parte. As outras vagas ficam abertas.',
      v_group_id,
      v_group_id::text || '-' || v_person::text
    );
  end loop;

  if private.group_filled_spots(v_group_id) >= v_total then
    raise exception 'party does not fit' using errcode = 'P0001';
  end if;
  perform private.mark_group_bounds(v_group_id);
  return v_group_id;
end;
$$;

create or replace function public.create_group_with_party(
  p_session_id uuid,
  p_open_spots integer,
  p_note text,
  p_companion_ids uuid[]
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
begin
  return public.create_group_with_party(
    p_session_id,
    p_open_spots,
    p_note,
    p_companion_ids,
    null
  );
end;
$$;

create or replace function public.create_group_with_party(
  p_session_id uuid,
  p_open_spots integer,
  p_note text,
  p_companion_ids uuid[],
  p_minimum_spots integer,
  p_entry_rules jsonb
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  v_id := public.create_group_with_party(
    p_session_id, p_open_spots, p_note, p_companion_ids, p_minimum_spots
  );
  if p_entry_rules is not null and p_entry_rules <> '{}'::jsonb then
    perform public.set_group_entry_rules(v_id, p_entry_rules);
    perform private.assert_seated_match_entry(v_id);
  end if;
  return v_id;
end;
$$;

create or replace function public.create_crew(
  p_name text,
  p_photo text,
  p_friend_ids uuid[]
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_name text := trim(coalesce(p_name, ''));
  v_photo text := nullif(trim(coalesce(p_photo, '')), '');
  v_id uuid;
  v_friend uuid;
  v_count integer;
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  perform private.claim_player_action(
    'create_crew',
    10,
    'Você atingiu o limite de equipes desta hora. Tente de novo mais tarde.'
  );
  if char_length(v_name) < 2 or char_length(v_name) > 40 then
    raise exception 'invalid crew name' using errcode = '22023';
  end if;
  if p_friend_ids is null or cardinality(p_friend_ids) = 0 then
    raise exception 'crew needs a friend' using errcode = '22023';
  end if;
  select count(distinct id) into v_count from unnest(p_friend_ids) as t(id);
  if v_count <> cardinality(p_friend_ids) or v_user = any (p_friend_ids) then
    raise exception 'invalid crew members' using errcode = '22023';
  end if;
  if v_count > 11 then
    raise exception 'crew too big' using errcode = '22023';
  end if;
  foreach v_friend in array p_friend_ids loop
    if not private.users_are_friends(v_user, v_friend) then
      raise exception 'not friend' using errcode = '42501';
    end if;
  end loop;

  insert into public.crews (name, photo_path, created_by)
  values (v_name, v_photo, v_user)
  returning id into v_id;

  insert into public.crew_members (crew_id, user_id, status)
  values (v_id, v_user, 'accepted');

  foreach v_friend in array p_friend_ids loop
    insert into public.crew_members (crew_id, user_id, status)
    values (v_id, v_friend, 'invited');
    perform private.post_app_notice(
      v_friend,
      'crew_invite',
      'Convite de turma',
      'Você foi chamado para a turma ' || v_name || '.',
      null,
      v_id::text
    );
  end loop;
  return v_id;
end;
$$;

create or replace function public.request_friend_by_username(p_username text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_name text := lower(trim(coalesce(p_username, '')));
  v_other uuid;
  v_row public.friendships%rowtype;
  v_id uuid;
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  perform private.claim_player_action(
    'friend_request',
    30,
    'Você atingiu o limite de pedidos de amizade desta hora. Tente de novo mais tarde.'
  );
  if left(v_name, 1) = '@' then
    v_name := substr(v_name, 2);
  end if;
  if v_name !~ '^[a-z0-9_]{3,20}$' then
    raise exception 'invalid username' using errcode = '22023';
  end if;
  select id into v_other from public.profiles where username = v_name;
  if v_other is null then
    raise exception 'user not found' using errcode = 'P0002';
  end if;
  if v_other = v_user then
    raise exception 'cannot friend self' using errcode = '22023';
  end if;

  select * into v_row
  from public.friendships
  where least(requester_id, addressee_id) = least(v_user, v_other)
    and greatest(requester_id, addressee_id) = greatest(v_user, v_other)
  for update;

  if found then
    if v_row.status = 'blocked' then
      raise exception 'user not found' using errcode = 'P0002';
    end if;
    if v_row.status = 'accepted' then
      raise exception 'already friends' using errcode = '23505';
    end if;
    if v_row.addressee_id = v_user then
      update public.friendships
        set status = 'accepted', updated_at = now()
        where id = v_row.id;
      perform private.post_app_notice(
        v_row.requester_id,
        'friend_accepted',
        'Amizade aceita',
        'Seu pedido de amizade foi aceito.',
        null,
        v_row.id::text
      );
      return v_row.id;
    end if;
    raise exception 'already requested' using errcode = '23505';
  end if;

  insert into public.friendships (requester_id, addressee_id, status)
  values (v_user, v_other, 'pending')
  returning id into v_id;

  perform private.post_app_notice(
    v_other,
    'friend_request',
    'Pedido de amizade',
    'Você recebeu um pedido de amizade.',
    null,
    v_id::text
  );
  return v_id;
end;
$$;

create or replace function public.request_friend_by_invite(p_code text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_owner uuid;
  v_username text;
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  select owner_id into v_owner
  from public.friend_invites
  where code = lower(trim(coalesce(p_code, '')));
  if v_owner is null then
    raise exception 'invite not found' using errcode = 'P0002';
  end if;
  select username into v_username from public.profiles where id = v_owner;
  if v_username is null then
    raise exception 'user not found' using errcode = 'P0002';
  end if;
  return public.request_friend_by_username(v_username);
end;
$$;

create or replace function public.claim_referral_code(p_code text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not private.try_claim_player_action('referral_claim', 10) then
    return 'rate_limited';
  end if;
  return private.attach_referral('player', auth.uid(), null, p_code, true);
end;
$$;

create or replace function public.claim_venue_referral(
  p_venue_id uuid,
  p_code text
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not exists (
    select 1 from public.venues
    where id = p_venue_id and owner_id = auth.uid()
  ) then
    if not private.is_admin() then
      raise exception 'not owner' using errcode = '42501';
    end if;
    perform private.admin_require();
  end if;
  if not private.try_claim_player_action('venue_referral_claim', 10) then
    return 'rate_limited';
  end if;
  return private.attach_referral('venue', null, p_venue_id, p_code, true);
end;
$$;
