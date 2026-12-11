-- Autoindicação não vale. A comissão sugerida é 5% e o estorno desconta.
-- A fila de dinheiro não devolve e-mail nem chave Pix.

\set ON_ERROR_STOP on

insert into auth.users (id, email, raw_user_meta_data)
values (
  'cb111111-1111-4111-8111-111111111111',
  'indicador@example.com',
  '{"display_name":"Indicador"}'
), (
  'cb222222-2222-4222-8222-222222222222',
  'dono-indicado@example.com',
  '{"display_name":"Dono Indicado"}'
)
on conflict (id) do nothing;

insert into public.admins (user_id)
values ('cb111111-1111-4111-8111-111111111111')
on conflict (user_id) do nothing;

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status
) values (
  'cb311111-1111-4111-8111-111111111111',
  'cb222222-2222-4222-8222-222222222222',
  'curitiba', 'Casa Indicada', 'Centro', 'Rua Indicada', '1',
  '80010000', -25.43, -49.27, 4000, 'cnpj', '41414141000141', '4191001411',
  'approved'
);

begin;
select set_config('request.jwt.claim.sub', 'cb111111-1111-4111-8111-111111111111', true);
select public.ensure_house_referrer('Indicador');
select set_config('request.jwt.claim.sub', 'cb222222-2222-4222-8222-222222222222', true);
select public.note_player_house_referral(
  'cb311111-1111-4111-8111-111111111111',
  (select code from public.house_referrers where user_id = 'cb111111-1111-4111-8111-111111111111')
);
select set_config('request.jwt.claim.sub', 'cb111111-1111-4111-8111-111111111111', true);
select set_config('request.jwt.claim.aal', 'aal2', true);
select private.confirm_house_referral('cb311111-1111-4111-8111-111111111111');
select public.accrue_house_referral(
  'cb311111-1111-4111-8111-111111111111', 10000, 'grupo-1', false
);
select public.accrue_house_referral(
  'cb311111-1111-4111-8111-111111111111', 10000, 'grupo-1', false
);
select public.accrue_house_referral(
  'cb311111-1111-4111-8111-111111111111', 10000, 'grupo-1', true
);
commit;

do $$
declare
  v_net integer;
  v_board text;
begin
  select coalesce(sum(case when kind = 'accrual' then amount_cents else -amount_cents end), 0)
    into v_net
  from public.house_referral_commissions;
  if v_net <> 0 then
    raise exception 'estorno deveria zerar os 5 por cento, saldo %', v_net;
  end if;
  perform set_config('request.jwt.claim.sub', 'cb111111-1111-4111-8111-111111111111', true);
  perform set_config('request.jwt.claim.aal', 'aal2', true);
  v_board := public.admin_house_referral_payouts()::text;
  if v_board like '%@%' or v_board like '%pix%' then
    raise exception 'fila expoe contato: %', v_board;
  end if;
end $$;

begin;
select set_config('request.jwt.claim.sub', 'cb222222-2222-4222-8222-222222222222', true);
select public.ensure_house_referrer('Dono Indicado');
do $$
declare
  v_code text;
begin
  select code into v_code from public.house_referrers
  where user_id = 'cb222222-2222-4222-8222-222222222222';
  begin
    perform public.note_player_house_referral(
      'cb311111-1111-4111-8111-111111111111', v_code
    );
    raise exception 'autoindicacao foi aceita';
  exception
    when sqlstate 'P0001' then
      null;
  end;
end $$;
rollback;
