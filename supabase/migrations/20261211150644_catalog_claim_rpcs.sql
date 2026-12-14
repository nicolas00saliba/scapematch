create or replace function public.submit_catalog_claim(p_catalog_id uuid, p_document text, p_phone text, p_postal_code text, p_income numeric, p_address_number text) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_catalog public.venue_catalog%rowtype;
  v_venue uuid;
  v_owner uuid := private.catalog_owner_id();
  v_doc text := public.normalize_document(p_document);
  v_phone text := nullif(pg_catalog.regexp_replace(coalesce(p_phone, ''), '\D', '', 'g'), '');
  v_cep text := nullif(pg_catalog.regexp_replace(coalesce(p_postal_code, ''), '\D', '', 'g'), '');
  v_number text := coalesce(nullif(pg_catalog.btrim(p_address_number), ''), 'S/N');
  v_id uuid;
  v_lat double precision;
  v_lng double precision;
  v_neighborhood text;
begin
  if v_uid is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if v_doc is null or (char_length(v_doc) <> 11 and char_length(v_doc) <> 14) then raise exception 'documento invalido' using errcode = '22023'; end if;
  if v_phone is null or v_phone !~ '^[0-9]{10,13}$' then raise exception 'telefone invalido' using errcode = '22023'; end if;
  if v_cep is null or v_cep !~ '^[0-9]{8}$' then raise exception 'cep invalido' using errcode = '22023'; end if;
  if p_income is null or p_income <= 0 then raise exception 'renda invalida' using errcode = '22023'; end if;
  select catalog.* into v_catalog from public.venue_catalog catalog where catalog.id = p_catalog_id for update;
  if not found then raise exception 'casa nao encontrada' using errcode = 'P0002'; end if;
  if v_catalog.city_id is null then raise exception 'cidade nao cadastrada' using errcode = 'P0002'; end if;
  v_venue := v_catalog.venue_id;
  if v_venue is null then
    select city.latitude, city.longitude into v_lat, v_lng from public.cities city where city.id = v_catalog.city_id;
    v_neighborhood := nullif(pg_catalog.btrim(v_catalog.city_name), '');
    perform pg_catalog.set_config('scapematch.catalog_venue', 'on', true);
    insert into public.venues (owner_id, city_id, name, neighborhood, street_address, address_number, latitude, longitude, status, is_partner, is_test)
    values (v_owner, v_catalog.city_id, v_catalog.name, v_neighborhood, v_catalog.address, v_number, v_lat, v_lng, 'pending', false, false)
    returning id into v_venue;
    perform pg_catalog.set_config('scapematch.catalog_venue', 'off', true);
    update public.venue_catalog set venue_id = v_venue where id = v_catalog.id;
  else
    if exists (select 1 from public.venue_claims claim where claim.venue_id = v_venue and claim.status = 'approved') then
      raise exception 'casa ja reivindicada' using errcode = 'P0001';
    end if;
  end if;
  perform pg_catalog.set_config('scapematch.claim_issue', 'on', true);
  insert into public.venue_claims (venue_id, claimant_id, note, submitted_document, submitted_phone, submitted_postal_code, submitted_income, submitted_address_number)
  values (v_venue, v_uid, 'catalogo', v_doc, v_phone, v_cep, p_income, v_number)
  returning id into v_id;
  perform pg_catalog.set_config('scapematch.claim_issue', 'off', true);
  return v_id;
exception when unique_violation then raise exception 'claim already open' using errcode = '23505';
end $$;
revoke all on function public.submit_catalog_claim(uuid, text, text, text, numeric, text) from public;
grant execute on function public.submit_catalog_claim(uuid, text, text, text, numeric, text) to authenticated, service_role;
