-- Parceira só entra pela aprovação do Admin.
-- O dono não marca is_partner nem troca a logo. Sala sem preço não vira grupo.

create or replace function private.venues_partner_lock()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null or private.is_admin_aal2() then
    return new;
  end if;
  if tg_op = 'INSERT' then
    new.is_partner := false;
    new.logo_asset := '';
    new.logo_on_dark := false;
    return new;
  end if;
  new.is_partner := old.is_partner;
  new.logo_asset := old.logo_asset;
  new.logo_on_dark := old.logo_on_dark;
  return new;
end;
$$;

revoke all on function private.venues_partner_lock()
  from public, anon, authenticated;

drop trigger if exists venues_partner_lock on public.venues;
create trigger venues_partner_lock
  before insert or update on public.venues
  for each row execute function private.venues_partner_lock();

comment on function private.venues_partner_lock() is
  'Congela is_partner, logo_asset e logo_on_dark para quem não é admin aal2. O mesmo critério de status, dono e PagBank.';

-- A ficha criada pela reivindicação do catálogo fica no dono técnico,
-- pendente e sem claimed_at. Sem esta chave, o guard entregaria a casa
-- ao jogador antes do Admin aprovar.
create or replace function private.venues_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    if auth.uid() is not null
      and not private.is_admin_aal2()
      and current_setting('scapematch.catalog_venue', true) is distinct from 'on'
    then
      new.owner_id := auth.uid();
      new.status := 'pending';
      new.reviewed_by := null;
      new.reviewed_at := null;
      new.referred_by := null;
      new.pagbank_account_id := null;
      new.suspended_at := null;
      new.deactivated_at := null;
      new.deactivated_by := null;
      new.deactivated_prev_suspended_at := null;
      new.pagbank_token_venue_id := null;
      new.featured_rank := null;
      new.official_email := null;
      new.official_phone := null;
      new.claimed_at := pg_catalog.now();
      if new.invite_id is not null then
        select i.badge
          into new.badge
        from public.partner_invites i
        where i.id = new.invite_id
          and i.active;
        if not found then
          raise exception 'unknown invite' using errcode = 'P0002';
        end if;
      else
        new.badge := null;
      end if;
    end if;
    if new.latitude is null or new.longitude is null then
      select c.latitude, c.longitude
        into new.latitude, new.longitude
      from public.cities c
      where c.id = new.city_id;
    end if;
    return new;
  end if;

  if auth.uid() is null then
    return new;
  end if;

  if not private.is_admin_aal2() then
    if old.owner_id is distinct from auth.uid() then
      raise exception 'not owner' using errcode = '42501';
    end if;
    new.owner_id := old.owner_id;
    new.status := old.status;
    new.reviewed_by := old.reviewed_by;
    new.reviewed_at := old.reviewed_at;
    new.badge := old.badge;
    new.invite_id := old.invite_id;
    if current_setting('scapematch.pagbank_share', true) is distinct from 'on' then
      new.pagbank_account_id := old.pagbank_account_id;
      new.pagbank_token_venue_id := old.pagbank_token_venue_id;
    end if;
    if current_setting('scapematch.unit_deactivation', true) is distinct from 'on' then
      new.suspended_at := old.suspended_at;
      new.deactivated_at := old.deactivated_at;
      new.deactivated_by := old.deactivated_by;
      new.deactivated_prev_suspended_at := old.deactivated_prev_suspended_at;
    end if;
    new.featured_rank := old.featured_rank;
    new.official_email := old.official_email;
    new.official_phone := old.official_phone;
    new.claimed_at := old.claimed_at;
    if old.status is distinct from 'pending'
      or old.pagbank_account_id is not null
    then
      new.company_type := old.company_type;
    end if;
    if current_setting('scapematch.referral_link', true) is distinct from 'on'
      or old.referred_by is not null
    then
      new.referred_by := old.referred_by;
    end if;
  end if;
  if new.suspended_at is null and new.deactivated_at is not null then
    new.deactivated_at := null;
    new.deactivated_by := null;
    new.deactivated_prev_suspended_at := null;
  end if;
  return new;
end;
$$;

create or replace function public.admin_review_venue(
  p_venue_id uuid,
  p_decision text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.admin_require();
  v_before text;
  v_wallet text;
  v_partner boolean;
begin
  if p_decision not in ('approved', 'rejected') then
    raise exception 'decisao invalida' using errcode = '22023';
  end if;
  select status into v_before from public.venues where id = p_venue_id for update;
  if not found then
    raise exception 'casa nao encontrada' using errcode = 'P0002';
  end if;
  if v_before <> 'pending' then
    raise exception 'casa nao esta pendente' using errcode = 'P0001';
  end if;
  update public.venues
  set status = p_decision,
      is_partner = case
        when p_decision = 'approved' then true
        else is_partner
      end,
      reviewed_by = v_uid,
      reviewed_at = pg_catalog.now()
  where id = p_venue_id;
  select pagbank_account_id, is_partner
    into v_wallet, v_partner
  from public.venues
  where id = p_venue_id;
  perform private.admin_audit(
    v_uid,
    'review_venue',
    'venues',
    p_venue_id::text,
    pg_catalog.jsonb_build_object('status', v_before),
    pg_catalog.jsonb_build_object(
      'status', p_decision,
      'is_partner', v_partner
    )
  );
  return pg_catalog.jsonb_build_object(
    'venue_id', p_venue_id,
    'status', p_decision,
    'is_partner', v_partner,
    'needs_subaccount', p_decision = 'approved'
      and (v_wallet is null or btrim(v_wallet) = '')
  );
end;
$$;

create or replace function private.review_venue(
  p_venue_id uuid,
  p_decision text,
  p_merge_into uuid
)
returns table (venue_id uuid, status text)
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid uuid := auth.uid();
  v_status text;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if not private.is_admin() then
    raise exception 'not admin' using errcode = '42501';
  end if;
  perform private.admin_require();
  if p_decision not in ('approved', 'rejected', 'merged') then
    raise exception 'invalid decision' using errcode = '22023';
  end if;

  select venue.status
    into v_status
  from public.venues venue
  where venue.id = p_venue_id
  for update;

  if not found then
    raise exception 'venue not found' using errcode = 'P0002';
  end if;
  if v_status <> 'pending' then
    raise exception 'venue not pending' using errcode = 'P0001';
  end if;

  if p_decision = 'merged' then
    if p_merge_into is null or p_merge_into = p_venue_id or not exists (
      select 1
      from public.venues venue
      where venue.id = p_merge_into
        and venue.status = 'approved'
    ) then
      raise exception 'invalid merge target' using errcode = '23503';
    end if;
    update public.venues as house
    set
      status = 'merged',
      merged_into = p_merge_into,
      reviewed_by = v_uid,
      reviewed_at = pg_catalog.now()
    where house.id = p_venue_id;
  else
    update public.venues as house
    set
      status = p_decision,
      is_partner = case
        when p_decision = 'approved' then true
        else house.is_partner
      end,
      reviewed_by = v_uid,
      reviewed_at = pg_catalog.now()
    where house.id = p_venue_id;
  end if;

  return query
  select p_venue_id, p_decision;
exception
  when unique_violation then
    raise exception 'duplicate document' using errcode = '23505';
end;
$$;

-- create_group copia rooms.price_cents. Nulo quebraria groups.price_cents.
create or replace function private.groups_require_price()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.price_cents is null then
    raise exception 'price unavailable' using errcode = 'P0001';
  end if;
  return new;
end;
$$;

revoke all on function private.groups_require_price()
  from public, anon, authenticated;

drop trigger if exists groups_price_required on public.groups;
create trigger groups_price_required
  before insert on public.groups
  for each row execute function private.groups_require_price();

comment on function private.groups_require_price() is
  'create_group e create_group_with_party recusam sala sem preço publicado.';
