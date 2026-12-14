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
        select i.badge into new.badge
        from public.partner_invites i
        where i.id = new.invite_id and i.active;
        if not found then
          raise exception 'unknown invite' using errcode = 'P0002';
        end if;
      else
        new.badge := null;
      end if;
    end if;
    if new.latitude is null or new.longitude is null then
      select c.latitude, c.longitude into new.latitude, new.longitude
      from public.cities c where c.id = new.city_id;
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
    if old.status is distinct from 'pending' or old.pagbank_account_id is not null then
      new.company_type := old.company_type;
    end if;
    if current_setting('scapematch.referral_link', true) is distinct from 'on' or old.referred_by is not null then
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
