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
