do $$
declare
  v_id uuid := 'b7c0a1a1-4c0a-4411-8a11-0000000000c1';
  v_email text := 'partners-unclaimed@catalog.escapematch.invalid';
  v_meta jsonb := '{"display_name":"Catálogo não reivindicado"}'::jsonb;
  v_has_password boolean;
begin
  if exists (
    select 1 from auth.users where id = v_id or email = v_email
  ) then
    return;
  end if;
  select exists (
    select 1
    from information_schema.columns
    where table_schema = 'auth'
      and table_name = 'users'
      and column_name = 'encrypted_password'
  ) into v_has_password;
  if v_has_password then
    insert into auth.users (
      instance_id, id, aud, role, email, encrypted_password,
      email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
      created_at, updated_at, confirmation_token, recovery_token
    )
    select
      '00000000-0000-0000-0000-000000000000',
      v_id,
      'authenticated',
      'authenticated',
      v_email,
      extensions.crypt(
        encode(extensions.gen_random_bytes(32), 'hex'),
        extensions.gen_salt('bf')
      ),
      pg_catalog.now(),
      '{"provider":"email","providers":["email"]}'::jsonb,
      v_meta,
      pg_catalog.now(),
      pg_catalog.now(),
      '',
      ''
    where not exists (select 1 from auth.users where id = v_id);
  else
    insert into auth.users (id, email, raw_user_meta_data)
    values (v_id, v_email, v_meta);
  end if;
end $$;

create or replace function private.catalog_owner_id()
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select id
  from auth.users
  where email = 'partners-unclaimed@catalog.escapematch.invalid'
  limit 1;
$$;

revoke all on function private.catalog_owner_id() from public, anon, authenticated;

create or replace function private.ensure_partner_venue(
  p_name text,
  p_city_id text,
  p_neighborhood text,
  p_street text,
  p_number text,
  p_logo text,
  p_logo_on_dark boolean,
  p_status text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
  v_owner uuid := private.catalog_owner_id();
  v_lat double precision;
  v_lng double precision;
begin
  select venue.id
    into v_id
  from public.venues venue
  where venue.city_id = p_city_id
    and venue.name_normalized = public.normalize_venue_name(p_name)
    and venue.status not in ('rejected', 'merged')
  limit 1;

  if v_id is null then
    select city.latitude, city.longitude
      into v_lat, v_lng
    from public.cities city
    where city.id = p_city_id;
    if v_lat is null then
      raise exception 'cidade inexistente' using errcode = 'P0002';
    end if;
    insert into public.venues (
      owner_id, city_id, name, neighborhood, street_address, address_number,
      latitude, longitude, status, is_partner, logo_asset, logo_on_dark,
      is_test
    )
    values (
      v_owner, p_city_id, p_name, p_neighborhood, p_street, p_number,
      v_lat, v_lng, p_status, true, p_logo, p_logo_on_dark, false
    )
    returning id into v_id;
  else
    update public.venues
    set
      is_partner = true,
      logo_asset = case when logo_asset = '' then p_logo else logo_asset end,
      logo_on_dark = p_logo_on_dark
    where id = v_id;
  end if;
  return v_id;
end;
$$;

revoke all on function private.ensure_partner_venue(text, text, text, text, text, text, boolean, text)
  from public, anon, authenticated, service_role;

create or replace function private.ensure_partner_room(
  p_venue_id uuid,
  p_name text,
  p_theme text,
  p_category text,
  p_capacity integer,
  p_minimum integer,
  p_duration integer,
  p_difficulty text,
  p_price integer,
  p_photo text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_room uuid;
begin
  select room.id
    into v_room
  from public.rooms room
  where room.venue_id = p_venue_id
    and room.name = p_name
  limit 1;
  if v_room is null then
    insert into public.rooms (
      venue_id, name, theme, category, capacity, minimum_players,
      duration_minutes, difficulty, price_cents
    )
    values (
      p_venue_id, p_name, p_theme, p_category, p_capacity, p_minimum,
      p_duration, p_difficulty, p_price
    )
    returning id into v_room;
  end if;
  if p_photo <> '' and not exists (
    select 1
    from public.room_photos photo
    where photo.room_id = v_room
      and photo.storage_path = p_photo
  ) then
    insert into public.room_photos (room_id, storage_path, sort_order)
    values (v_room, p_photo, 0);
  end if;
end;
$$;

revoke all on function private.ensure_partner_room(
  uuid, text, text, text, integer, integer, integer, text, integer, text
) from public, anon, authenticated, service_role;
