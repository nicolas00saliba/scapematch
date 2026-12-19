-- Check-in da reserva no EscapeMatch.
--
-- O comparecimento continua em public.session_checkins e o carimbo do
-- Passaporte continua em public.confirm_session_attendance. O QR não
-- substitui essa regra: ele só aponta o jogador. Ingresso cancelado,
-- estornado ou não pago não conclui o check-in.
--
-- Não aplicar no remoto sem o Nícolas. O app lê estas funções; a
-- migration fica no PR até a aprovação.

create table public.checkin_passes (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  venue_id uuid not null references public.venues (id) on delete cascade,
  group_id uuid not null references public.groups (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  room_id uuid not null references public.rooms (id) on delete cascade,
  token text not null,
  token_hash text not null,
  short_code text not null,
  created_at timestamptz not null default pg_catalog.now(),
  unique (group_id, user_id),
  unique (token_hash),
  unique (short_code),
  constraint checkin_passes_token_hex check (token ~ '^[0-9a-f]{64}$'),
  constraint checkin_passes_short_code check (
    short_code ~ '^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{8}$'
  )
);

comment on table public.checkin_passes is
  'Token do QR de check-in, um por jogador na sessão. A API não lê a tabela: só as funções devolvem o token ao próprio jogador.';

create index checkin_passes_by_venue
  on public.checkin_passes (venue_id, created_at desc);

alter table public.checkin_passes enable row level security;

revoke all on table public.checkin_passes
  from public, anon, authenticated, service_role, bot_readonly;

create table public.session_recaps (
  group_id uuid primary key references public.groups (id) on delete cascade,
  venue_id uuid not null references public.venues (id) on delete cascade,
  room_id uuid not null references public.rooms (id) on delete cascade,
  elapsed_seconds integer,
  escaped boolean,
  photo_at timestamptz,
  recorded_by uuid not null references auth.users (id),
  created_at timestamptz not null default pg_catalog.now(),
  updated_at timestamptz,
  constraint session_recaps_result check (
    (
      elapsed_seconds is null
      and escaped is null
    )
    or (
      elapsed_seconds is not null
      and escaped is not null
      and elapsed_seconds >= 1
    )
  )
);

comment on table public.session_recaps is
  'Tempo, resultado e foto do grupo que o jogador vê na reserva. O ranking de tempo, quando ligado, recebe a mesma marca.';

alter table public.session_recaps enable row level security;

revoke all on table public.session_recaps
  from public, anon, authenticated, service_role;

create table public.checkin_redeem_attempts (
  actor_id uuid not null,
  attempted_at timestamptz not null default pg_catalog.now()
);

comment on table public.checkin_redeem_attempts is
  'Tentativas de validar um código. Corta força bruta do código curto.';

create index checkin_redeem_attempts_by_actor
  on public.checkin_redeem_attempts (actor_id, attempted_at desc);

alter table public.checkin_redeem_attempts enable row level security;

revoke all on table public.checkin_redeem_attempts
  from public, anon, authenticated, service_role, bot_readonly;

create or replace function private.checkin_is_house(p_venue_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select private.owns_venue(p_venue_id)
    or exists (
      select 1
      from public.venue_staff staff
      where staff.venue_id = p_venue_id
        and staff.user_id = (select auth.uid())
        and staff.status = 'accepted'
    );
$$;

revoke all on function private.checkin_is_house(uuid)
  from public, anon, authenticated, service_role;

create or replace function private.checkin_short_code()
returns text
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_bytes bytea;
  v_out text := '';
  v_i integer;
begin
  v_bytes := extensions.gen_random_bytes(8);
  for v_i in 0..7 loop
    v_out := v_out || pg_catalog.substr(
      v_alphabet,
      (pg_catalog.get_byte(v_bytes, v_i) % 32) + 1,
      1
    );
  end loop;
  return v_out;
end;
$$;

revoke all on function private.checkin_short_code()
  from public, anon, authenticated, service_role;

create or replace function private.checkin_status_from_error(p_message text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case p_message
    when 'group cancelled' then 'cancelled'
    when 'session not started' then 'session_not_started'
    when 'not member' then 'not_member'
    when 'reserva estornada' then 'refunded'
    when 'reserva nao paga' then 'unpaid'
    when 'not owner' then 'forbidden'
    when 'group not found' then 'not_found'
    else 'failed'
  end;
$$;

revoke all on function private.checkin_status_from_error(text)
  from public, anon, authenticated, service_role;

-- Dono ou equipe aceita. Quem não é da casa continua 'not owner',
-- inclusive o próprio jogador. p_require_started vale para o botão
-- manual. O QR (redeem_checkin_code) passa false: pago já entra,
-- antes do horário, no estilo do ingresso.
create or replace function private.apply_session_checkin(
  p_group_id uuid,
  p_user_id uuid,
  p_require_started boolean
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_group public.groups%rowtype;
  v_member public.group_members%rowtype;
  v_id uuid;
  v_charge uuid;
  v_had boolean;
  v_has boolean;
  v_already boolean;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  select * into v_group from public.groups where id = p_group_id;
  if v_group.id is null then
    raise exception 'group not found' using errcode = 'P0002';
  end if;
  if not private.checkin_is_house(v_group.venue_id) then
    if not private.is_admin() then
      raise exception 'not owner' using errcode = '42501';
    end if;
    perform private.admin_require();
  end if;
  if v_group.cancelled_at is not null then
    raise exception 'group cancelled' using errcode = 'P0001';
  end if;
  if p_require_started and v_group.starts_at > pg_catalog.now() then
    raise exception 'session not started' using errcode = 'P0001';
  end if;
  select * into v_member
  from public.group_members
  where group_id = p_group_id
    and user_id = p_user_id
    and attendance <> 'cancelled';
  if v_member.id is null then
    raise exception 'not member' using errcode = 'P0002';
  end if;
  if v_member.refund_status is distinct from 'none' then
    raise exception 'reserva estornada' using errcode = 'P0001';
  end if;
  if v_member.payment_status is distinct from 'paid' then
    raise exception 'reserva nao paga' using errcode = 'P0001';
  end if;
  if not exists (
    select 1
    from public.payment_charges c
    where c.guest_seat = false
      and c.status = 'paid'
      and c.refunded_at is null
      and (
        c.member_id = v_member.id
        or (
          c.member_id is null
          and c.group_id = p_group_id
          and c.user_id = p_user_id
        )
      )
  ) then
    raise exception 'reserva nao paga' using errcode = 'P0001';
  end if;

  insert into public.session_checkins (
    venue_id, group_id, user_id, room_id, marked_by
  ) values (
    v_group.venue_id, p_group_id, p_user_id, v_group.room_id, v_uid
  )
  on conflict (group_id, user_id) do nothing
  returning id into v_id;
  v_already := v_id is null;
  if v_already then
    select id into v_id
    from public.session_checkins
    where group_id = p_group_id
      and user_id = p_user_id;
  else
    perform private.admin_audit(
      v_uid,
      'confirm_session_attendance',
      'session_checkins',
      v_id::text,
      null,
      pg_catalog.jsonb_build_object(
        'group_id', p_group_id,
        'user_id', p_user_id,
        'venue_id', v_group.venue_id,
        'room_id', v_group.room_id
      )
    );
  end if;

  select exists (
    select 1
    from public.passport_plays p
    join public.payment_charges c on c.id = p.payment_charge_id
    where c.guest_seat = false
      and p.reversed_at is null
      and (
        c.member_id = v_member.id
        or (
          c.member_id is null
          and c.group_id = p_group_id
          and c.user_id = p_user_id
        )
      )
  ) into v_had;
  for v_charge in
    select c.id
    from public.payment_charges c
    where c.guest_seat = false
      and (
        c.member_id = v_member.id
        or (
          c.member_id is null
          and c.group_id = p_group_id
          and c.user_id = p_user_id
        )
      )
  loop
    perform private.passport_apply_charge(v_charge);
  end loop;
  select exists (
    select 1
    from public.passport_plays p
    join public.payment_charges c on c.id = p.payment_charge_id
    where c.guest_seat = false
      and p.reversed_at is null
      and (
        c.member_id = v_member.id
        or (
          c.member_id is null
          and c.group_id = p_group_id
          and c.user_id = p_user_id
        )
      )
  ) into v_has;

  return pg_catalog.jsonb_build_object(
    'already', v_already,
    'stamped', v_has and not v_had
  );
end;
$$;

revoke all on function private.apply_session_checkin(uuid, uuid, boolean)
  from public, anon, authenticated, service_role;

create or replace function public.confirm_session_attendance(
  p_group_id uuid,
  p_user_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  return private.apply_session_checkin(p_group_id, p_user_id, true);
end;
$$;

revoke all on function public.confirm_session_attendance(uuid, uuid)
  from public, anon, service_role;
grant execute on function public.confirm_session_attendance(uuid, uuid)
  to authenticated;

create or replace function private.checkin_seat_paid(p_member_id uuid)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_member public.group_members%rowtype;
begin
  select * into v_member
  from public.group_members
  where id = p_member_id;
  if v_member.id is null then
    return 'not_member';
  end if;
  if v_member.attendance = 'cancelled' then
    return 'seat_cancelled';
  end if;
  if v_member.refund_status is distinct from 'none' then
    return 'refunded';
  end if;
  if v_member.payment_status is distinct from 'paid' then
    return 'unpaid';
  end if;
  if not exists (
    select 1
    from public.payment_charges c
    where c.guest_seat = false
      and c.status = 'paid'
      and c.refunded_at is null
      and (
        c.member_id = v_member.id
        or (
          c.member_id is null
          and c.group_id = v_member.group_id
          and c.user_id = v_member.user_id
        )
      )
  ) then
    return 'unpaid';
  end if;
  return 'ok';
end;
$$;

revoke all on function private.checkin_seat_paid(uuid)
  from public, anon, authenticated, service_role;

create or replace function private.issue_checkin_pass(
  p_group public.groups,
  p_user_id uuid
)
returns public.checkin_passes
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_row public.checkin_passes%rowtype;
  v_token text;
  v_short text;
  v_try integer;
begin
  select * into v_row
  from public.checkin_passes
  where group_id = p_group.id
    and user_id = p_user_id;
  if v_row.id is not null then
    return v_row;
  end if;

  v_token := encode(extensions.gen_random_bytes(32), 'hex');
  v_short := null;
  for v_try in 1..8 loop
    v_short := private.checkin_short_code();
    exit when not exists (
      select 1 from public.checkin_passes where short_code = v_short
    );
    v_short := null;
  end loop;
  if v_short is null then
    raise exception 'nao foi possivel gerar o codigo' using errcode = 'P0001';
  end if;

  insert into public.checkin_passes (
    venue_id, group_id, user_id, room_id, token, token_hash, short_code
  ) values (
    p_group.venue_id,
    p_group.id,
    p_user_id,
    p_group.room_id,
    v_token,
    encode(extensions.digest(convert_to(v_token, 'UTF8'), 'sha256'), 'hex'),
    v_short
  )
  on conflict (group_id, user_id) do nothing;

  select * into v_row
  from public.checkin_passes
  where group_id = p_group.id
    and user_id = p_user_id;
  return v_row;
end;
$$;

revoke all on function private.issue_checkin_pass(public.groups, uuid)
  from public, anon, authenticated, service_role;

create or replace function public.my_checkin_pass(p_group_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_group public.groups%rowtype;
  v_member public.group_members%rowtype;
  v_seat text;
  v_pass public.checkin_passes%rowtype;
  v_recap public.session_recaps%rowtype;
  v_checked boolean;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  select * into v_group from public.groups where id = p_group_id;
  if v_group.id is null then
    return pg_catalog.jsonb_build_object('status', 'not_member');
  end if;
  select * into v_member
  from public.group_members
  where group_id = p_group_id
    and user_id = v_uid
  order by case when attendance = 'cancelled' then 1 else 0 end, joined_at
  limit 1;
  if v_member.id is null then
    return pg_catalog.jsonb_build_object('status', 'not_member');
  end if;
  if v_group.cancelled_at is not null then
    return pg_catalog.jsonb_build_object('status', 'cancelled');
  end if;
  v_seat := private.checkin_seat_paid(v_member.id);
  if v_seat <> 'ok' then
    return pg_catalog.jsonb_build_object('status', v_seat);
  end if;

  v_pass := private.issue_checkin_pass(v_group, v_uid);
  select * into v_recap
  from public.session_recaps
  where group_id = p_group_id;
  select exists (
    select 1
    from public.session_checkins
    where group_id = p_group_id
      and user_id = v_uid
  ) into v_checked;

  return pg_catalog.jsonb_build_object(
    'status', case when v_checked then 'checked_in' else 'ready' end,
    'payload', 'EM1.' || v_pass.token,
    'short_code', v_pass.short_code,
    'checked_in', v_checked,
    'elapsed_seconds', v_recap.elapsed_seconds,
    'escaped', v_recap.escaped,
    'photo_path', case
      when v_recap.photo_at is null then null
      else v_group.venue_id::text || '/' || v_group.id::text || '.jpg'
    end
  );
end;
$$;

revoke all on function public.my_checkin_pass(uuid)
  from public, anon, service_role;
grant execute on function public.my_checkin_pass(uuid) to authenticated;

create or replace function public.redeem_checkin_code(p_code text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_raw text;
  v_token text;
  v_short text;
  v_hash text;
  v_pass public.checkin_passes%rowtype;
  v_name text;
  v_recent integer;
  v_raw_result jsonb;
  v_status text;
  v_manages_some boolean;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;

  delete from public.checkin_redeem_attempts
  where attempted_at < pg_catalog.now() - interval '1 hour';
  insert into public.checkin_redeem_attempts (actor_id)
  values (v_uid);
  select count(*)::integer into v_recent
  from public.checkin_redeem_attempts
  where actor_id = v_uid
    and attempted_at > pg_catalog.now() - interval '1 minute';
  if v_recent > 30 then
    return pg_catalog.jsonb_build_object('status', 'rate_limited');
  end if;

  v_raw := pg_catalog.btrim(coalesce(p_code, ''));
  if pg_catalog.lower(pg_catalog.left(v_raw, 4)) = 'em1.' then
    v_token := pg_catalog.lower(pg_catalog.btrim(pg_catalog.substr(v_raw, 5)));
    if v_token !~ '^[0-9a-f]{64}$' then
      return pg_catalog.jsonb_build_object('status', 'not_found');
    end if;
    v_hash := encode(
      extensions.digest(convert_to(v_token, 'UTF8'), 'sha256'),
      'hex'
    );
    select * into v_pass
    from public.checkin_passes
    where token_hash = v_hash;
  else
    v_short := pg_catalog.upper(
      pg_catalog.regexp_replace(v_raw, '[[:space:]-]', '', 'g')
    );
    if v_short !~ '^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{8}$' then
      return pg_catalog.jsonb_build_object('status', 'not_found');
    end if;
    select * into v_pass
    from public.checkin_passes
    where short_code = v_short;
  end if;

  if v_pass.id is null then
    return pg_catalog.jsonb_build_object('status', 'not_found');
  end if;

  if not private.checkin_is_house(v_pass.venue_id) then
    if private.is_admin() then
      perform private.admin_require();
    else
      select
        exists (
          select 1 from public.venues where owner_id = v_uid
        )
        or exists (
          select 1
          from public.venue_staff staff
          where staff.user_id = v_uid
            and staff.status = 'accepted'
        )
      into v_manages_some;
      if v_manages_some then
        return pg_catalog.jsonb_build_object('status', 'wrong_house');
      end if;
      return pg_catalog.jsonb_build_object('status', 'forbidden');
    end if;
  end if;

  begin
    v_raw_result := private.apply_session_checkin(
      v_pass.group_id,
      v_pass.user_id,
      false
    );
  exception
    when sqlstate '28000' then
      raise;
    when others then
      return pg_catalog.jsonb_build_object(
        'status',
        private.checkin_status_from_error(sqlerrm)
      );
  end;

  select display_name into v_name
  from public.group_members
  where group_id = v_pass.group_id
    and user_id = v_pass.user_id
    and attendance <> 'cancelled'
  limit 1;
  v_status := case
    when coalesce((v_raw_result ->> 'already')::boolean, false) then 'already'
    else 'checked_in'
  end;
  return pg_catalog.jsonb_build_object(
    'status', v_status,
    'player_name', v_name,
    'group_id', v_pass.group_id,
    'user_id', v_pass.user_id,
    'stamped', v_raw_result -> 'stamped'
  );
end;
$$;

revoke all on function public.redeem_checkin_code(text)
  from public, anon, service_role;
grant execute on function public.redeem_checkin_code(text) to authenticated;

create or replace function private.checkin_require_recap_group(p_group_id uuid)
returns public.groups
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_group public.groups%rowtype;
begin
  if auth.uid() is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  select * into v_group from public.groups where id = p_group_id;
  if v_group.id is null then
    raise exception 'group not found' using errcode = 'P0002';
  end if;
  if not private.checkin_is_house(v_group.venue_id) then
    if not private.is_admin() then
      raise exception 'not owner' using errcode = '42501';
    end if;
    perform private.admin_require();
  end if;
  return v_group;
end;
$$;

revoke all on function private.checkin_require_recap_group(uuid)
  from public, anon, authenticated, service_role;

create or replace function public.record_session_recap(
  p_group_id uuid,
  p_elapsed_seconds integer,
  p_escaped boolean
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_group public.groups%rowtype;
  v_actor uuid := auth.uid();
  v_duration integer;
  v_entry uuid;
begin
  v_group := private.checkin_require_recap_group(p_group_id);
  if v_group.cancelled_at is not null then
    return pg_catalog.jsonb_build_object('status', 'cancelled');
  end if;
  if v_group.starts_at > pg_catalog.now() then
    return pg_catalog.jsonb_build_object('status', 'session_not_started');
  end if;
  if not exists (
    select 1 from public.session_checkins where group_id = p_group_id
  ) then
    return pg_catalog.jsonb_build_object('status', 'no_checkin');
  end if;
  select duration_minutes * 60 into v_duration
  from public.rooms
  where id = v_group.room_id;
  if p_escaped is null
    or p_elapsed_seconds is null
    or p_elapsed_seconds < 1
    or v_duration is null
    or p_elapsed_seconds > v_duration
  then
    return pg_catalog.jsonb_build_object('status', 'invalid_time');
  end if;

  insert into public.session_recaps (
    group_id, venue_id, room_id, elapsed_seconds, escaped, recorded_by
  ) values (
    v_group.id, v_group.venue_id, v_group.room_id,
    p_elapsed_seconds, p_escaped, v_actor
  )
  on conflict (group_id) do update
    set elapsed_seconds = excluded.elapsed_seconds,
        escaped = excluded.escaped,
        updated_at = pg_catalog.now(),
        recorded_by = excluded.recorded_by;

  perform private.admin_audit(
    v_actor,
    'record_session_recap',
    'session_recaps',
    p_group_id::text,
    null,
    pg_catalog.jsonb_build_object(
      'elapsed_seconds', p_elapsed_seconds,
      'escaped', p_escaped
    )
  );

  if private.room_time_enabled() then
    begin
      perform public.record_room_time(
        p_group_id, p_elapsed_seconds, p_escaped, null, null
      );
    exception
      when sqlstate 'P0001' then
        if sqlerrm <> 'Este grupo já tem tempo lançado. Edite a linha.' then
          raise;
        end if;
        select entry.id into v_entry
        from public.room_time_entries entry
        where entry.group_id = p_group_id
          and entry.removed_at is null;
        if v_entry is null then
          raise;
        end if;
        perform public.edit_room_time(
          v_entry, p_elapsed_seconds, p_escaped, null, null
        );
    end;
  end if;

  return pg_catalog.jsonb_build_object(
    'status', 'saved',
    'elapsed_seconds', p_elapsed_seconds,
    'escaped', p_escaped
  );
end;
$$;

revoke all on function public.record_session_recap(uuid, integer, boolean)
  from public, anon, service_role;
grant execute on function public.record_session_recap(uuid, integer, boolean)
  to authenticated;

create or replace function public.attach_session_photo(p_group_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_group public.groups%rowtype;
  v_actor uuid := auth.uid();
begin
  v_group := private.checkin_require_recap_group(p_group_id);
  if v_group.cancelled_at is not null then
    return pg_catalog.jsonb_build_object('status', 'cancelled');
  end if;
  insert into public.session_recaps (
    group_id, venue_id, room_id, photo_at, recorded_by
  ) values (
    v_group.id, v_group.venue_id, v_group.room_id, pg_catalog.now(), v_actor
  )
  on conflict (group_id) do update
    set photo_at = pg_catalog.now(),
        updated_at = pg_catalog.now(),
        recorded_by = excluded.recorded_by;
  perform private.admin_audit(
    v_actor,
    'attach_session_photo',
    'session_recaps',
    p_group_id::text,
    null,
    pg_catalog.jsonb_build_object(
      'path', v_group.venue_id::text || '/' || v_group.id::text || '.jpg'
    )
  );
  return pg_catalog.jsonb_build_object(
    'status', 'saved',
    'photo_path', v_group.venue_id::text || '/' || v_group.id::text || '.jpg'
  );
end;
$$;

revoke all on function public.attach_session_photo(uuid)
  from public, anon, service_role;
grant execute on function public.attach_session_photo(uuid) to authenticated;

create or replace function public.clear_session_photo(p_group_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_group public.groups%rowtype;
  v_actor uuid := auth.uid();
begin
  v_group := private.checkin_require_recap_group(p_group_id);
  update public.session_recaps
  set photo_at = null,
      updated_at = pg_catalog.now(),
      recorded_by = v_actor
  where group_id = p_group_id
    and photo_at is not null;
  perform private.admin_audit(
    v_actor,
    'clear_session_photo',
    'session_recaps',
    p_group_id::text,
    null,
    pg_catalog.jsonb_build_object('photo_at', null)
  );
  return pg_catalog.jsonb_build_object('status', 'saved');
end;
$$;

revoke all on function public.clear_session_photo(uuid)
  from public, anon, service_role;
grant execute on function public.clear_session_photo(uuid) to authenticated;

create or replace function public.house_session_recap(p_group_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_group public.groups%rowtype;
  v_recap public.session_recaps%rowtype;
begin
  v_group := private.checkin_require_recap_group(p_group_id);
  select * into v_recap
  from public.session_recaps
  where group_id = p_group_id;
  if v_recap.group_id is null then
    return pg_catalog.jsonb_build_object('status', 'empty');
  end if;
  return pg_catalog.jsonb_build_object(
    'status', 'ready',
    'elapsed_seconds', v_recap.elapsed_seconds,
    'escaped', v_recap.escaped,
    'has_photo', v_recap.photo_at is not null,
    'photo_path', case
      when v_recap.photo_at is null then null
      else v_group.venue_id::text || '/' || v_group.id::text || '.jpg'
    end
  );
end;
$$;

revoke all on function public.house_session_recap(uuid)
  from public, anon, service_role;
grant execute on function public.house_session_recap(uuid) to authenticated;

create or replace function private.session_photo_access(
  p_name text,
  p_write boolean
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_venue uuid;
  v_group uuid;
  v_file text;
  v_uid uuid := auth.uid();
begin
  if p_name is null or pg_catalog.strpos(p_name, '/') = 0 then
    return false;
  end if;
  if pg_catalog.split_part(p_name, '/', 3) <> '' then
    return false;
  end if;
  begin
    v_venue := pg_catalog.split_part(p_name, '/', 1)::uuid;
    v_file := pg_catalog.lower(pg_catalog.split_part(p_name, '/', 2));
    if v_file !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.jpg$' then
      return false;
    end if;
    v_group := pg_catalog.replace(v_file, '.jpg', '')::uuid;
  exception
    when invalid_text_representation then
      return false;
  end;
  if not exists (
    select 1
    from public.groups g
    where g.id = v_group
      and g.venue_id = v_venue
  ) then
    return false;
  end if;
  if private.checkin_is_house(v_venue) or private.is_admin() then
    return true;
  end if;
  if p_write or v_uid is null then
    return false;
  end if;
  return exists (
    select 1
    from public.group_members member
    where member.group_id = v_group
      and member.user_id = v_uid
      and member.attendance <> 'cancelled'
      and member.payment_status = 'paid'
      and member.refund_status = 'none'
  );
end;
$$;

revoke all on function private.session_photo_access(text, boolean)
  from public, anon, service_role;
grant execute on function private.session_photo_access(text, boolean)
  to authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'session-photos',
  'session-photos',
  false,
  10485760,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
set
  public = false,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists session_photos_select on storage.objects;
create policy session_photos_select on storage.objects
  for select to authenticated
  using (
    bucket_id = 'session-photos'
    and private.session_photo_access(name, false)
  );

drop policy if exists session_photos_insert on storage.objects;
create policy session_photos_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'session-photos'
    and private.session_photo_access(name, true)
  );

drop policy if exists session_photos_update on storage.objects;
create policy session_photos_update on storage.objects
  for update to authenticated
  using (
    bucket_id = 'session-photos'
    and private.session_photo_access(name, true)
  )
  with check (
    bucket_id = 'session-photos'
    and private.session_photo_access(name, true)
  );

drop policy if exists session_photos_delete on storage.objects;
create policy session_photos_delete on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'session-photos'
    and private.session_photo_access(name, true)
  );
