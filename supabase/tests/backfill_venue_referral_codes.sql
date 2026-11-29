-- Casas sem código de indicação recebem um de 8 caracteres.
-- Quem já tem código não troca: o link enviado continuaria válido.
-- Roda dentro de uma transação e desfaz.

\set ON_ERROR_STOP on

begin;

insert into auth.users (id, email, raw_user_meta_data) values
  ('b1110000-0000-4000-8000-0000000000b1', 'backfill-ref@example.com', '{"display_name":"Backfill"}');

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status, created_at
) values
  ('b1110000-0000-4000-8000-0000000000c1', 'b1110000-0000-4000-8000-0000000000b1',
   'curitiba', 'Casa Com Codigo', 'Centro', 'Rua Um', '1', '80020000',
   -25.43, -49.27, 5000, 'cnpj', '29110000000101', '41988881111', 'approved',
   now() - interval '2 days'),
  ('b1110000-0000-4000-8000-0000000000c2', 'b1110000-0000-4000-8000-0000000000b1',
   'curitiba', 'Casa Sem Codigo', 'Centro', 'Rua Dois', '2', '80020001',
   -25.43, -49.27, 5000, 'cnpj', '29110000000202', '41988881112', 'pending',
   now() - interval '1 day');

do $$
declare
  v_kept text;
  v_before integer;
  v_filled integer;
  v_after text;
  v_same text;
begin
  select code into strict v_kept
  from public.referral_codes
  where owner_venue_id = 'b1110000-0000-4000-8000-0000000000c1';

  if v_kept is null or v_kept !~ '^[A-Z0-9]{8}$' then
    raise exception 'o insert deveria ter gerado um código de 8 caracteres';
  end if;

  delete from public.referral_codes
  where owner_venue_id = 'b1110000-0000-4000-8000-0000000000c2';

  select count(*) into v_before
  from public.referral_codes
  where owner_venue_id = 'b1110000-0000-4000-8000-0000000000c2';
  if v_before <> 0 then
    raise exception 'a unidade de teste deveria estar sem código';
  end if;

  v_filled := private.backfill_venue_referral_codes();
  if v_filled < 1 then
    raise exception 'o backfill deveria preencher a casa sem código, preencheu %', v_filled;
  end if;

  select code into strict v_same
  from public.referral_codes
  where owner_venue_id = 'b1110000-0000-4000-8000-0000000000c1';
  if v_same is distinct from v_kept then
    raise exception 'o backfill trocou um código que já existia';
  end if;

  select code into v_after
  from public.referral_codes
  where owner_venue_id = 'b1110000-0000-4000-8000-0000000000c2';
  if v_after is null or v_after !~ '^[A-Z0-9]{8}$' then
    raise exception 'a casa sem código não recebeu um código de 8 caracteres';
  end if;
  if v_after = v_kept then
    raise exception 'as duas casas ficaram com o mesmo código';
  end if;

  -- Segunda chamada é ociosa: ninguém perde o código.
  if private.backfill_venue_referral_codes() <> 0 then
    raise exception 'o segundo backfill não deveria criar código novo';
  end if;
  select code into strict v_same
  from public.referral_codes
  where owner_venue_id = 'b1110000-0000-4000-8000-0000000000c1';
  if v_same is distinct from v_kept then
    raise exception 'a segunda passagem do backfill trocou um código existente';
  end if;
end $$;

rollback;
