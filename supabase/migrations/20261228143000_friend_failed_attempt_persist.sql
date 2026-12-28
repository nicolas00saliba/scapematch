-- Pedido de amizade que falha continua no limite de 30 por hora.
-- O raise desfaz a transação, então a tentativa malsucedida é gravada
-- numa conexão à parte. Convite inexistente também conta. O convite que
-- chama o username não conta duas vezes. A mensagem de usuário bloqueado
-- continua "user not found".
-- Não aplicar no projeto remoto neste PR.

create schema if not exists extensions;

do $$
begin
  if not exists (select 1 from pg_extension where extname = 'dblink') then
    create extension dblink with schema extensions;
  end if;
end $$;

create or replace function private.persist_friend_attempt(p_uid uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_conn text := 'escapematch_friend_attempt';
begin
  if p_uid is null then
    return;
  end if;

  begin
    perform extensions.dblink_disconnect(v_conn);
  exception
    when others then
      null;
  end;

  perform extensions.dblink_connect(
    v_conn,
    'dbname=' || pg_catalog.current_database()
  );
  perform extensions.dblink_exec(
    v_conn,
    'insert into public.player_action_attempts (actor_id, action) values ('
      || pg_catalog.quote_literal(p_uid::text)
      || '::uuid, ''friend_request'')'
  );
  perform extensions.dblink_disconnect(v_conn);
exception
  when others then
    begin
      perform extensions.dblink_disconnect(v_conn);
    exception
      when others then
        null;
    end;
    raise;
end;
$$;

revoke all on function private.persist_friend_attempt(uuid)
  from public, anon, authenticated, service_role, bot_readonly;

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
  v_claimed boolean := coalesce(
    pg_catalog.current_setting('escapematch.friend_request_claimed', true),
    ''
  ) = '1';
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if not v_claimed then
    perform private.claim_player_action(
      'friend_request',
      30,
      'Você atingiu o limite de pedidos de amizade desta hora. Tente de novo mais tarde.'
    );
  end if;
  if left(v_name, 1) = '@' then
    v_name := substr(v_name, 2);
  end if;
  if v_name !~ '^[a-z0-9_]{3,20}$' then
    perform private.persist_friend_attempt(v_user);
    raise exception 'invalid username' using errcode = '22023';
  end if;
  select id into v_other from public.profiles where username = v_name;
  if v_other is null then
    perform private.persist_friend_attempt(v_user);
    raise exception 'user not found' using errcode = 'P0002';
  end if;
  if v_other = v_user then
    perform private.persist_friend_attempt(v_user);
    raise exception 'cannot friend self' using errcode = '22023';
  end if;

  select * into v_row
  from public.friendships
  where least(requester_id, addressee_id) = least(v_user, v_other)
    and greatest(requester_id, addressee_id) = greatest(v_user, v_other)
  for update;

  if found then
    if v_row.status = 'blocked' then
      perform private.persist_friend_attempt(v_user);
      raise exception 'user not found' using errcode = 'P0002';
    end if;
    if v_row.status = 'accepted' then
      perform private.persist_friend_attempt(v_user);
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
    perform private.persist_friend_attempt(v_user);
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
  select owner_id into v_owner
  from public.friend_invites
  where code = lower(trim(coalesce(p_code, '')));
  if v_owner is null then
    perform private.persist_friend_attempt(v_user);
    raise exception 'invite not found' using errcode = 'P0002';
  end if;
  select username into v_username from public.profiles where id = v_owner;
  if v_username is null then
    perform private.persist_friend_attempt(v_user);
    raise exception 'user not found' using errcode = 'P0002';
  end if;
  perform pg_catalog.set_config('escapematch.friend_request_claimed', '1', true);
  v_id := public.request_friend_by_username(v_username);
  perform pg_catalog.set_config('escapematch.friend_request_claimed', '0', true);
  return v_id;
end;
$$;
