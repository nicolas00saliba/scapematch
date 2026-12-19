-- O prazo para confirmar o grupo passa a ser 1 h antes do início,
-- mesmo quando a sessão ainda está a mais de 24 h. Grupos abertos
-- que nasceram com o corte antigo de 24 h ganham o prazo novo.
-- Não cria tabela. Não aplicado no remoto.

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

  if v_session.starts_at - interval '1 hour' > pg_catalog.now() then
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

revoke all on function public.create_group(uuid, integer, text, integer)
  from public, anon;
grant execute on function public.create_group(uuid, integer, text, integer)
  to authenticated, service_role;

-- Grupos ainda abertos, sem confirmação, cujo prazo antigo caiu antes
-- de 1 h do início. Quem já passou desse horário novo permanece como está:
-- o cron de expire_unconfirmed_groups trata o prazo vencido.
update public.groups
set closes_at = starts_at - interval '1 hour'
where cancelled_at is null
  and confirmed_at is null
  and starts_at - interval '1 hour' > pg_catalog.now()
  and (
    closes_at is null
    or closes_at < starts_at - interval '1 hour'
  );
