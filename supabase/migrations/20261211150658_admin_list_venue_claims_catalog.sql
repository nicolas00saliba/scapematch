create or replace function public.admin_list_venue_claims() returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.admin_require();
  return coalesce((
    select pg_catalog.jsonb_agg(row_to_json(s) order by s.created_at)
    from (
      select claim.id, claim.venue_id, venue.name as venue_name, claim.claimant_id,
        coalesce(profile.display_name, 'Conta') as claimant_label, claim.created_at,
        case when venue.status = 'pending' then 'nova' else 'reivindicacao' end as kind,
        (select count(*) from public.venue_claims other where other.venue_id = claim.venue_id and other.status = 'pending') as pending_count,
        coalesce(duplicate_house.name, '') as duplicate_name,
        (venue.official_email is not null and pg_catalog.btrim(venue.official_email) <> '') as has_official_email,
        (venue.official_phone is not null and pg_catalog.btrim(venue.official_phone) <> '') as has_official_phone
      from public.venue_claims claim
      join public.venues venue on venue.id = claim.venue_id
      left join public.profiles profile on profile.id = claim.claimant_id
      left join public.venues duplicate_house on duplicate_house.id = venue.possible_duplicate_of
      where claim.status = 'pending'
      order by claim.created_at
    ) s
  ), '[]'::jsonb);
end $$;
