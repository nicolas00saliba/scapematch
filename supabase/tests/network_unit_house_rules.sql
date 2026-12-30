-- Janela só em reserva nova, teto de 48 h, documento com dígito,
-- unidade aprovada que volta para análise e unidade suspensa.
-- Não fala com o projeto remoto.
-- supabase/migrations/20261230201000_network_unit_house_rules.sql

\set ON_ERROR_STOP on

insert into auth.users (id, email, raw_user_meta_data)
values
  (
    'a8111111-1111-4111-8111-111111111111',
    'dono-regra@example.com',
    '{"display_name":"Dono Regra"}'
  ),
  (
    'a8222222-2222-4222-8222-222222222222',
    'jogador-regra@example.com',
    '{"display_name":"Jogador Regra"}'
  )
on conflict (id) do nothing;

insert into public.profiles (id, display_name)
values
  ('a8111111-1111-4111-8111-111111111111', 'Dono Regra'),
  ('a8222222-2222-4222-8222-222222222222', 'Jogador Regra')
on conflict (id) do nothing;

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, phone, latitude, longitude, status, is_partner, is_test,
  document_kind, document_number, income_value, company_type, claimed_at,
  pagbank_account_id
) values (
  'b8111111-1111-4111-8111-111111111101',
  'a8111111-1111-4111-8111-111111111111',
  'curitiba', 'Casa Regra Fiscal', 'Centro', 'Rua da Regra', '10',
  '80010010', '41988883001', -25.43, -49.27, 'approved', true, false,
  'cnpj', '40120000000140', 9000, 'LIMITED', pg_catalog.now(),
  'ACCO_regra_fiscal'
);

insert into public.rooms (
  id, venue_id, name, theme, capacity, minimum_players, duration_minutes,
  difficulty, price_cents, cancel_window_minutes
) values (
  'b8222222-2222-4222-8222-222222222201',
  'b8111111-1111-4111-8111-111111111101',
  'Sala da regra', 'teste', 6, 2, 60, 'medium', 8490, 360
);

insert into private.venue_cancel_window_rules (venue_id, cancel_window_minutes)
values ('b8111111-1111-4111-8111-111111111101', 360)
on conflict (venue_id) do update
set cancel_window_minutes = excluded.cancel_window_minutes;

do $$
declare
  v_owner uuid := 'a8111111-1111-4111-8111-111111111111';
  v_player uuid := 'a8222222-2222-4222-8222-222222222222';
  v_venue uuid := 'b8111111-1111-4111-8111-111111111101';
  v_room uuid := 'b8222222-2222-4222-8222-222222222201';
  v_group uuid := 'b8333333-3333-4333-8333-333333333301';
  v_pending uuid := 'b8333333-3333-4333-8333-333333333302';
  v_failed boolean;
  v_profile jsonb;
  v_status text;
  v_account text;
  v_window integer;
begin
  if has_function_privilege('bot_readonly', 'private.is_valid_cnpj(text)', 'execute') then
    raise exception 'bot_readonly executa a validação de CNPJ';
  end if;

  perform set_config('request.jwt.claim.sub', '', true);
  insert into public.groups (
    id, city_id, venue_id, room_id, starts_at, total_spots, minimum_spots,
    price_cents, cancel_window_minutes, created_by, confirmed_at
  ) values
    (
      v_group, 'curitiba', v_venue, v_room,
      pg_catalog.now() + interval '2 days',
      4, 2, 8490, 360, v_owner, pg_catalog.now()
    ),
    (
      v_pending, 'curitiba', v_venue, v_room,
      pg_catalog.now() + interval '3 days',
      4, 2, 8490, 360, v_owner, pg_catalog.now()
    );
  insert into public.group_members (
    id, group_id, user_id, display_name, is_creator, payment_status
  ) values
    ('b8444444-4444-4444-8444-444444444401', v_group, v_player, 'Jog', false, 'paid'),
    ('b8444444-4444-4444-8444-444444444402', v_pending, v_player, 'Jog', false, 'pending');

  perform set_config('request.jwt.claim.sub', v_owner::text, true);
  perform set_config('request.jwt.claim.aal', 'aal1', true);

  -- Reserva paga e pendente mantêm a janela. A sala passa a valer para a próxima.
  perform public.set_my_unit_cancel_window(v_venue, 120, false);
  select cancel_window_minutes into v_window from public.groups where id = v_group;
  if v_window is distinct from 360 then
    raise exception 'grupo pago mudou a janela para %', v_window;
  end if;
  select cancel_window_minutes into v_window from public.groups where id = v_pending;
  if v_window is distinct from 360 then
    raise exception 'grupo pendente mudou a janela para %', v_window;
  end if;
  select cancel_window_minutes into v_window from public.rooms where id = v_room;
  if v_window is distinct from 120 then
    raise exception 'sala não passou a valer 120 para reserva nova: %', v_window;
  end if;

  -- Acima de 48 h é recusado. 0 e 2880 valem.
  v_failed := false;
  begin
    perform public.set_my_unit_cancel_window(v_venue, 2881, false);
  exception
    when others then
      v_failed := true;
      if sqlerrm not like '%janela invalida%' then
        raise;
      end if;
  end;
  if not v_failed then
    raise exception 'janela acima de 48 h foi aceita';
  end if;
  perform public.set_my_unit_cancel_window(v_venue, 0, false);
  perform public.set_my_unit_cancel_window(v_venue, 2880, false);

  -- CNPJ com dígito inválido é recusado e a unidade continua aprovada.
  v_failed := false;
  begin
    perform public.update_my_unit_fiscal(
      v_venue, '80010010', '41988883001', 'Rua da Regra', '10',
      'cnpj', '30120000000191', 9000, 'LIMITED'
    );
  exception
    when others then
      v_failed := true;
      if sqlerrm not like '%documento invalido%' then
        raise;
      end if;
  end;
  if not v_failed then
    raise exception 'CNPJ com dígito inválido foi aceito';
  end if;
  v_failed := false;
  begin
    perform public.update_my_unit_fiscal(
      v_venue, '80010010', '41988883001', 'Rua da Regra', '10',
      'cpf', '12345678901', 9000, 'LIMITED'
    );
  exception
    when others then
      v_failed := true;
      if sqlerrm not like '%documento invalido%' then
        raise;
      end if;
  end;
  if not v_failed then
    raise exception 'CPF com dígito inválido foi aceito';
  end if;
  select status into v_status from public.venues where id = v_venue;
  if v_status is distinct from 'approved' then
    raise exception 'documento inválido tirou a unidade de aprovada';
  end if;

  -- Troca de renda em unidade aprovada volta para análise e mantém a PagBank.
  v_profile := public.update_my_unit_fiscal(
    v_venue, '80010010', '41988883001', 'Rua da Regra', '10',
    'cnpj', '40120000000140', 9500, 'LIMITED'
  );
  if (v_profile ->> 'returned_to_review') is distinct from 'true' then
    raise exception 'troca fiscal não avisou a volta para análise: %', v_profile;
  end if;
  select status, pagbank_account_id into v_status, v_account
  from public.venues where id = v_venue;
  if v_status is distinct from 'pending' then
    raise exception 'unidade aprovada não voltou para análise: %', v_status;
  end if;
  if v_account is distinct from 'ACCO_regra_fiscal' then
    raise exception 'troca fiscal desligou a conta PagBank';
  end if;

  -- Unidade ainda pendente continua editável sem novo ciclo.
  perform set_config('request.jwt.claim.sub', '', true);
  update public.venues
  set status = 'pending', income_value = 9500
  where id = v_venue;
  perform set_config('request.jwt.claim.sub', v_owner::text, true);
  v_profile := public.update_my_unit_fiscal(
    v_venue, '80010010', '41988883001', 'Rua da Regra', '10',
    'cnpj', '40120000000220', 9600, 'MEI'
  );
  if (v_profile ->> 'returned_to_review') is distinct from 'false' then
    raise exception 'unidade pendente foi tratada como nova análise';
  end if;

  -- Unidade suspensa não muda a janela.
  perform set_config('request.jwt.claim.sub', '', true);
  update public.venues
  set suspended_at = pg_catalog.now(), status = 'approved'
  where id = v_venue;
  perform set_config('request.jwt.claim.sub', v_owner::text, true);
  v_failed := false;
  begin
    perform public.set_my_unit_cancel_window(v_venue, 180, false);
  exception
    when others then
      v_failed := true;
      if sqlerrm not like '%casa indisponivel%' then
        raise;
      end if;
  end;
  if not v_failed then
    raise exception 'unidade suspensa alterou a janela';
  end if;

  v_profile := public.my_unit_house_profile(v_venue);
  if (v_profile ->> 'suspended') is distinct from 'true' then
    raise exception 'perfil da unidade suspensa não marcou suspended: %', v_profile;
  end if;

  -- Unidade suspensa também não troca os dados fiscais.
  v_failed := false;
  begin
    perform public.update_my_unit_fiscal(
      v_venue, '80010010', '41988883001', 'Rua da Regra', '10',
      'cnpj', '40120000000220', 9700, 'MEI'
    );
  exception
    when others then
      v_failed := true;
      if sqlerrm not like '%casa indisponivel%' then
        raise;
      end if;
  end;
  if not v_failed then
    raise exception 'unidade suspensa alterou os dados fiscais';
  end if;

  -- Unidade desativada não muda a janela nem os dados fiscais.
  perform set_config('request.jwt.claim.sub', '', true);
  update public.venues
  set deactivated_at = pg_catalog.now(),
      deactivated_by = v_owner
  where id = v_venue;
  perform set_config('request.jwt.claim.sub', v_owner::text, true);
  v_profile := public.my_unit_house_profile(v_venue);
  if (v_profile ->> 'deactivated') is distinct from 'true' then
    raise exception 'perfil da unidade desativada não marcou deactivated: %', v_profile;
  end if;
  v_failed := false;
  begin
    perform public.set_my_unit_cancel_window(v_venue, 180, false);
  exception
    when others then
      v_failed := true;
      if sqlerrm not like '%casa indisponivel%' then
        raise;
      end if;
  end;
  if not v_failed then
    raise exception 'unidade desativada alterou a janela';
  end if;
  v_failed := false;
  begin
    perform public.update_my_unit_fiscal(
      v_venue, '80010010', '41988883001', 'Rua da Regra', '10',
      'cnpj', '40120000000220', 9700, 'MEI'
    );
  exception
    when others then
      v_failed := true;
      if sqlerrm not like '%casa indisponivel%' then
        raise;
      end if;
  end;
  if not v_failed then
    raise exception 'unidade desativada alterou os dados fiscais';
  end if;
end $$;
