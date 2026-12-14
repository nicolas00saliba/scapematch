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
  select venue.status into v_status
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
      select 1 from public.venues venue
      where venue.id = p_merge_into and venue.status = 'approved'
    ) then
      raise exception 'invalid merge target' using errcode = '23503';
    end if;
    update public.venues as house
    set status = 'merged', merged_into = p_merge_into,
        reviewed_by = v_uid, reviewed_at = pg_catalog.now()
    where house.id = p_venue_id;
  else
    update public.venues as house
    set status = p_decision,
        is_partner = case when p_decision = 'approved' then true else house.is_partner end,
        reviewed_by = v_uid,
        reviewed_at = pg_catalog.now()
    where house.id = p_venue_id;
  end if;
  return query select p_venue_id, p_decision;
exception
  when unique_violation then
    raise exception 'duplicate document' using errcode = '23505';
end;
$$;
