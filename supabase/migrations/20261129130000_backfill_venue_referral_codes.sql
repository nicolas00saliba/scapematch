-- Casas sem código de indicação recebem um de 8 caracteres.
-- Quem já tem código não troca: o link enviado continuaria válido.
-- O formato permanece [A-Z0-9]{8}; a geração continua a de private.ensure_venue_code.

create or replace function private.backfill_venue_referral_codes()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  r record;
  v_filled integer := 0;
  v_code text;
begin
  for r in
    select v.id
    from public.venues v
    where not exists (
      select 1
      from public.referral_codes c
      where c.owner_venue_id = v.id
    )
  loop
    v_code := private.ensure_venue_code(r.id);
    if v_code is not null then
      v_filled := v_filled + 1;
    end if;
  end loop;
  return v_filled;
end;
$$;

revoke all on function private.backfill_venue_referral_codes()
  from public, anon, authenticated, service_role;

select private.backfill_venue_referral_codes();
