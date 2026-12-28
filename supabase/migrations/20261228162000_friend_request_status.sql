-- Tira o dblink. Pedido de amizade inválido conta na mesma transação
-- quando o app pede o status. As funções antigas continuam devolvendo
-- uuid e o mesmo erro, para as versões já instaladas. O convite com
-- status não chama a função de username, então conta uma vez.
-- Não aplicar no projeto remoto neste PR.

drop function if exists private.persist_friend_attempt(uuid);
drop extension if exists dblink;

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

create or replace function private.friend_request_status(p_username text)
returns text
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
  if left(v_name, 1) = '@' then
    v_name := substr(v_name, 2);
  end if;
  if v_name !~ '^[a-z0-9_]{3,20}$' then
    return 'invalid_username';
  end if;
  select id into v_other from public.profiles where username = v_name;
  if v_other is null then
    return 'user_not_found';
  end if;
  if v_other = v_user then
    return 'cannot_friend_self';
  end if;

  select * into v_row
  from public.friendships
  where least(requester_id, addressee_id) = least(v_user, v_other)
    and greatest(requester_id, addressee_id) = greatest(v_user, v_other)
  for update;

  if found then
    if v_row.status = 'blocked' then
      return 'user_not_found';
    end if;
    if v_row.status = 'accepted' then
      return 'already_friends';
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
      return 'ok';
    end if;
    return 'already_requested';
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
  return 'ok';
end;
$$;

revoke all on function private.friend_request_status(text)
  from public, anon, authenticated, service_role, bot_readonly;

create or replace function public.request_friend_by_username(
  p_username text,
  p_return_status boolean
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if p_return_status is distinct from true then
    raise exception 'invalid username' using errcode = '22023';
  end if;
  if not private.try_claim_player_action('friend_request', 30) then
    return 'rate_limited';
  end if;
  return private.friend_request_status(p_username);
end;
$$;

create or replace function public.request_friend_by_invite(
  p_code text,
  p_return_status boolean
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_owner uuid;
  v_username text;
begin
  if auth.uid() is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if p_return_status is distinct from true then
    raise exception 'invite not found' using errcode = 'P0002';
  end if;
  if not private.try_claim_player_action('friend_request', 30) then
    return 'rate_limited';
  end if;
  select owner_id into v_owner
  from public.friend_invites
  where code = lower(trim(coalesce(p_code, '')));
  if v_owner is null then
    return 'invite_not_found';
  end if;
  select username into v_username from public.profiles where id = v_owner;
  if v_username is null then
    return 'user_not_found';
  end if;
  return private.friend_request_status(v_username);
end;
$$;

revoke all on function public.request_friend_by_username(text, boolean)
  from public, anon, authenticated;
revoke all on function public.request_friend_by_invite(text, boolean)
  from public, anon, authenticated;
grant execute on function public.request_friend_by_username(text, boolean)
  to authenticated, service_role;
grant execute on function public.request_friend_by_invite(text, boolean)
  to authenticated, service_role;
