-- Casa indicada paga 5 pontos a menos na comissão padrão (25% vira 20%).
-- O desconto é permanente, tem piso 0 e não acumula com override de casa.
-- Roda dentro de uma transação e desfaz.

\set ON_ERROR_STOP on

begin;

insert into auth.users (id, email, raw_user_meta_data) values
  ('d5000000-0000-4000-8000-0000000000a1', 'indica@example.com', '{"display_name":"Indica"}'),
  ('d5000000-0000-4000-8000-0000000000a2', 'indicada@example.com', '{"display_name":"Indicada"}'),
  ('d5000000-0000-4000-8000-0000000000a3', 'outra@example.com', '{"display_name":"Outra"}');

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status, created_at
) values
  ('d5000000-0000-4000-8000-0000000000c1', 'd5000000-0000-4000-8000-0000000000a1',
   'curitiba', 'Casa Que Indica', 'Centro', 'Rua Um', '1', '80020000',
   -25.43, -49.27, 5000, 'cnpj', '30500000000101', '41988885001', 'approved',
   now() - interval '3 days'),
  ('d5000000-0000-4000-8000-0000000000c2', 'd5000000-0000-4000-8000-0000000000a2',
   'curitiba', 'Casa Indicada', 'Centro', 'Rua Dois', '2', '80020001',
   -25.43, -49.27, 5000, 'cnpj', '30500000000202', '41988885002', 'approved',
   now() - interval '2 days'),
  ('d5000000-0000-4000-8000-0000000000c3', 'd5000000-0000-4000-8000-0000000000a3',
   'curitiba', 'Casa Sem Indicacao', 'Centro', 'Rua Tres', '3', '80020002',
   -25.43, -49.27, 5000, 'cnpj', '30500000000303', '41988885003', 'approved',
   now() - interval '1 day'),
  ('d5000000-0000-4000-8000-0000000000c4', 'd5000000-0000-4000-8000-0000000000a3',
   'curitiba', 'Casa Indicada Com Override', 'Centro', 'Rua Quatro', '4', '80020003',
   -25.43, -49.27, 5000, 'cnpj', '30500000000404', '41988885004', 'pending',
   now());

update public.venues
set referred_by = 'd5000000-0000-4000-8000-0000000000c1'
where id in (
  'd5000000-0000-4000-8000-0000000000c2',
  'd5000000-0000-4000-8000-0000000000c4'
);

insert into public.venue_commissions (venue_id, commission_bps, updated_by)
values (
  'd5000000-0000-4000-8000-0000000000c4',
  1000,
  'd5000000-0000-4000-8000-0000000000a3'
);

-- A suíte local pode ter deixado a comissão da plataforma noutro valor.
-- O caso de produto é 25% padrão, 20% com indicação.
update public.platform_settings
set commission_bps = 2500
where id = 1;

do $$
declare
  v_discount integer;
  v_plain integer;
  v_override integer;
  v_public jsonb;
  v_floor integer;
  v_kept uuid;
begin
  select referred_venue_commission_discount_bps into strict v_discount
  from public.referral_program_settings
  where id = 1;
  if v_discount is distinct from 500 then
    raise exception 'o desconto padrão deveria ser 500 bps, veio %', v_discount;
  end if;

  perform set_config('role', 'service_role', true);
  v_public := public.reward_rules_public();
  select public.commission_bps_for_venue('d5000000-0000-4000-8000-0000000000c2')
    into v_discount;
  select public.commission_bps_for_venue('d5000000-0000-4000-8000-0000000000c3')
    into v_plain;
  select public.commission_bps_for_venue('d5000000-0000-4000-8000-0000000000c4')
    into v_override;
  perform set_config('role', 'none', true);

  if (v_public ->> 'referred_venue_commission_discount_bps')::integer
    is distinct from 500
  then
    raise exception 'a rpc publica não devolveu o desconto %', v_public;
  end if;
  if v_plain is distinct from 2500 then
    raise exception 'casa sem indicação deveria ficar em 25%%, veio %', v_plain;
  end if;
  if v_discount is distinct from 2000 then
    raise exception 'casa indicada deveria ficar em 20%%, veio %', v_discount;
  end if;
  if v_override is distinct from 1000 then
    raise exception 'override da casa não deveria acumular o desconto, veio %', v_override;
  end if;

  -- Piso 0: desconto maior que a comissão padrão não fica negativo.
  update public.referral_program_settings
  set referred_venue_commission_discount_bps = 3000
  where id = 1;
  perform set_config('role', 'service_role', true);
  select public.commission_bps_for_venue('d5000000-0000-4000-8000-0000000000c2')
    into v_floor;
  perform set_config('role', 'none', true);
  if v_floor is distinct from 0 then
    raise exception 'o piso do desconto deveria ser 0, veio %', v_floor;
  end if;

  -- Valor configurável: 700 bps tira 7 pontos da padrão.
  update public.referral_program_settings
  set referred_venue_commission_discount_bps = 700
  where id = 1;
  perform set_config('role', 'service_role', true);
  select public.commission_bps_for_venue('d5000000-0000-4000-8000-0000000000c2')
    into v_discount;
  perform set_config('role', 'none', true);
  if v_discount is distinct from 1800 then
    raise exception 'com desconto de 700 bps deveria ficar 18%%, veio %', v_discount;
  end if;

  -- Permanente: referred_by continua valendo depois da leitura.
  select referred_by into v_kept
  from public.venues
  where id = 'd5000000-0000-4000-8000-0000000000c2';
  if v_kept is distinct from 'd5000000-0000-4000-8000-0000000000c1' then
    raise exception 'a indicação da casa não deveria ter sido apagada';
  end if;
end $$;

rollback;
