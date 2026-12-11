-- Autoindicação não vale. O padrão é 5% da parte da EscapeMatch, por 12 meses. O estorno desconta.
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
  '80010000', -25.43, -49.27, 4000, 'cnpj', '41414141000141',   '4191001411',
  'pending'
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
select public.admin_review_venue(
  'cb311111-1111-4111-8111-111111111111', 'approved'
);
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
  v_points integer;
  v_mails integer;
  v_status text;
begin
  select coalesce(sum(amount_cents), 0)
    into v_net
  from public.house_referral_commissions
  where kind = 'accrual'
    and payout_status <> 'void';
  if v_net <> 0 then
    raise exception 'estorno deveria zerar os 5 por cento, saldo %', v_net;
  end if;
  if not exists (
    select 1 from public.scape_point_entries
    where user_id = 'cb111111-1111-4111-8111-111111111111'
      and client_key = 'house-referral'
      and kind = 'accrual'
  ) then
    raise exception 'escape points nao foram creditados';
  end if;
  select available_points into v_points
  from private.scape_balances('cb111111-1111-4111-8111-111111111111');
  if v_points <> 0 then
    raise exception 'estorno nao devolveu os pontos, saldo %', v_points;
  end if;
  select count(*) into v_mails
  from public.house_referral_emails
  where kind = 'commission';
  if v_mails <> 2 then
    raise exception 'e-mail de comissao duplicado ou faltando: %', v_mails;
  end if;
  select status into v_status
  from public.house_referrals
  where venue_id = 'cb311111-1111-4111-8111-111111111111';
  if v_status <> 'confirmed' then
    raise exception 'aprovacao nao confirmou a indicacao: %', v_status;
  end if;
  perform set_config('request.jwt.claim.sub', 'cb111111-1111-4111-8111-111111111111', true);
  perform set_config('request.jwt.claim.aal', 'aal2', true);
  v_board := public.admin_house_referral_payouts()::text;
  if v_board like '%@%' or v_board like '%pix%' then
    raise exception 'fila expoe contato: %', v_board;
  end if;
end $$;

begin;
select set_config('request.jwt.claim.sub', 'cb111111-1111-4111-8111-111111111111', true);
select public.set_house_referrer_payout('pix', 'indicador@example.com', 'Indicador', null);
select public.accrue_house_referral(
  'cb311111-1111-4111-8111-111111111111', 10000, 'grupo-pix', false
);
select set_config('request.jwt.claim.aal', 'aal2', true);
do $$
declare
  v_open integer;
begin
  select coalesce(sum(amount_cents), 0) into v_open
  from public.house_referral_commissions
  where source_id = 'grupo-pix'
    and kind = 'accrual'
    and payout_status = 'open';
  if v_open <> 500 then
    raise exception 'fila aberta deveria ter 500, tem %', v_open;
  end if;
end $$;
select public.accrue_house_referral(
  'cb311111-1111-4111-8111-111111111111', 10000, 'grupo-pix', true
);
do $$
declare
  v_open integer;
begin
  select coalesce(sum(amount_cents), 0) into v_open
  from public.house_referral_commissions
  where source_id = 'grupo-pix'
    and kind = 'accrual'
    and payout_status = 'open';
  if v_open <> 0 then
    raise exception 'estorno nao abateu a fila, aberto %', v_open;
  end if;
end $$;
commit;

insert into auth.users (id, email, raw_user_meta_data)
values (
  'cb444444-4444-4444-8444-444444444444',
  'indicador-doc@example.com',
  '{"display_name":"Indicador Doc"}'
), (
  'cb555555-5555-4555-8555-555555555555',
  'dono-doc@example.com',
  '{"display_name":"Dono Doc"}'
)
on conflict (id) do nothing;

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status, is_test
) values (
  'cb644444-4444-4444-8444-444444444444',
  'cb444444-4444-4444-8444-444444444444',
  'curitiba', 'Casa Teste Doc', 'Centro', 'Rua Doc', '2',
  '80010000', -25.43, -49.27, 4000, 'cnpj', '51515151000151', '4191001515',
  'approved', true
);

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status
) values (
  'cb755555-5555-4555-8555-555555555555',
  'cb555555-5555-4555-8555-555555555555',
  'curitiba', 'Casa Doc', 'Centro', 'Rua Doc', '3',
  '80010000', -25.43, -49.27, 4000, 'cnpj', '51515151000151', '4191001516',
  'pending'
);

begin;
select set_config('request.jwt.claim.sub', 'cb444444-4444-4444-8444-444444444444', true);
select public.ensure_house_referrer('Indicador Doc');
select set_config('request.jwt.claim.sub', 'cb555555-5555-4555-8555-555555555555', true);
select public.note_player_house_referral(
  'cb755555-5555-4555-8555-555555555555',
  (select code from public.house_referrers where user_id = 'cb444444-4444-4444-8444-444444444444')
);
select set_config('request.jwt.claim.sub', 'cb111111-1111-4111-8111-111111111111', true);
select set_config('request.jwt.claim.aal', 'aal2', true);
select public.admin_review_venue(
  'cb755555-5555-4555-8555-555555555555', 'approved'
);
do $$
declare
  v_status text;
begin
  select status into v_status
  from public.house_referrals
  where venue_id = 'cb755555-5555-4555-8555-555555555555';
  if v_status is distinct from 'rejected' then
    raise exception 'documento sem pix nao bloqueou: %', v_status;
  end if;
end $$;
commit;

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
    raise exception 'autoindicacao foi aceita' using errcode = 'P0010';
  exception
    when sqlstate 'P0001' then
      null;
  end;
end $$;
rollback;
