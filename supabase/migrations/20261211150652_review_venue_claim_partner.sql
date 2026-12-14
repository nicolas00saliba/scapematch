create or replace function private.review_venue_claim(p_claim_id uuid, p_decision text) returns table (claim_id uuid, status text, venue_id uuid) language plpgsql security definer set search_path = '' as $$
#variable_conflict use_column
declare
  v_uid uuid := auth.uid();
  v_claim public.venue_claims%rowtype;
  v_updated integer;
begin
  if v_uid is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if not private.is_admin() then raise exception 'not admin' using errcode = '42501'; end if;
  perform private.admin_require();
  if p_decision not in ('approved', 'rejected') then raise exception 'invalid decision' using errcode = '22023'; end if;
  select claim.* into v_claim from public.venue_claims claim where claim.id = p_claim_id for update;
  if not found then raise exception 'claim not found' using errcode = 'P0002'; end if;
  if v_claim.status <> 'pending' then raise exception 'claim not pending' using errcode = 'P0001'; end if;
  if p_decision = 'approved' then
    perform 1 from public.venues house where house.id = v_claim.venue_id for update;
    update public.venues as house
    set owner_id = v_claim.claimant_id,
        claimed_at = pg_catalog.now(),
        status = 'approved',
        is_partner = true,
        document_number = coalesce(house.document_number, v_claim.submitted_document),
        phone = coalesce(house.phone, v_claim.submitted_phone),
        postal_code = coalesce(house.postal_code, v_claim.submitted_postal_code),
        income_value = coalesce(house.income_value, v_claim.submitted_income),
        address_number = case when v_claim.submitted_address_number is null then house.address_number else v_claim.submitted_address_number end
    where house.id = v_claim.venue_id
      and house.claimed_at is null
      and (house.status = 'approved' or house.status = 'pending')
      and house.owner_id is distinct from v_claim.claimant_id;
    get diagnostics v_updated = row_count;
    if v_updated <> 1 then raise exception 'already_claimed' using errcode = 'P0001'; end if;
    update public.venue_claims as claim set status = 'approved', reviewed_by = v_uid, reviewed_at = pg_catalog.now() where claim.id = p_claim_id;
    perform pg_catalog.set_config('scapematch.claim_issue', 'on', true);
    update public.venue_claims claim set status = 'rejected', reviewed_at = pg_catalog.now()
    where claim.venue_id = v_claim.venue_id and claim.status = 'pending' and claim.claimant_id is distinct from v_claim.claimant_id;
    perform pg_catalog.set_config('scapematch.claim_issue', 'off', true);
    update public.venue_catalog as catalog set is_partner = true where catalog.venue_id = v_claim.venue_id;
    if v_claim.pending_venue_id is not null then
      update public.venues as pending_house
      set status = 'merged', merged_into = v_claim.venue_id, reviewed_by = v_uid, reviewed_at = pg_catalog.now()
      where pending_house.id = v_claim.pending_venue_id and pending_house.owner_id = v_claim.claimant_id and pending_house.status = 'pending';
    end if;
    perform private.venue_claim_audit(v_claim.venue_id, v_claim.claimant_id, v_uid, 'approve');
  else
    update public.venue_claims as claim set status = 'rejected', reviewed_by = v_uid, reviewed_at = pg_catalog.now() where claim.id = p_claim_id;
    perform private.venue_claim_audit(v_claim.venue_id, v_claim.claimant_id, v_uid, 'reject');
  end if;
  return query select p_claim_id, p_decision, v_claim.venue_id;
end $$;
