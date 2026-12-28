-- Exclusão de conta preserva denúncias para moderação.
-- Cobre delete_my_account de quem denunciou e de quem foi denunciado,
-- e a exclusão da linha em auth.users. Não fala com o remoto.

\set ON_ERROR_STOP on

begin;

insert into auth.users (id, email, raw_user_meta_data) values
  (
    'a2000000-0000-4000-8000-000000000001',
    'dora-exclusao@example.com',
    pg_catalog.jsonb_build_object(
      'display_name', 'Dora Exclusao',
      'birth_date', ((now() at time zone 'America/Sao_Paulo')::date - interval '25 years')::date::text
    )
  ),
  (
    'a2000000-0000-4000-8000-000000000002',
    'elias-exclusao@example.com',
    pg_catalog.jsonb_build_object(
      'display_name', 'Elias Exclusao',
      'birth_date', ((now() at time zone 'America/Sao_Paulo')::date - interval '27 years')::date::text
    )
  ),
  (
    'a2000000-0000-4000-8000-000000000003',
    'casa-exclusao@example.com',
    '{"display_name":"Casa Exclusao"}'
  ),
  (
    'a2000000-0000-4000-8000-000000000004',
    'admin-exclusao@example.com',
    '{"display_name":"Admin Exclusao"}'
  ),
  (
    'a2000000-0000-4000-8000-000000000005',
    'fabio-exclusao@example.com',
    pg_catalog.jsonb_build_object(
      'display_name', 'Fabio Exclusao',
      'birth_date', ((now() at time zone 'America/Sao_Paulo')::date - interval '23 years')::date::text
    )
  );

insert into public.admins (user_id)
values ('a2000000-0000-4000-8000-000000000004');

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status
) values (
  'a2100000-0000-4000-8000-000000000001',
  'a2000000-0000-4000-8000-000000000003',
  'curitiba', 'Casa Exclusao Denuncia', 'Centro', 'Rua da Guarda', '9',
  '80010000', -25.43, -49.27, 4000, 'cnpj', '73000000000992', '4191000098',
  'approved'
);

insert into public.rooms (
  id, venue_id, name, theme, capacity, minimum_players, duration_minutes,
  difficulty, price_cents
) values (
  'a2200000-0000-4000-8000-000000000001',
  'a2100000-0000-4000-8000-000000000001',
  'Sala Exclusao Denuncia', '', 6, 2, 60, 'medium', 9000
);

insert into public.room_sessions (id, room_id, starts_at, availability)
values (
  'a2300000-0000-4000-8000-000000000001',
  'a2200000-0000-4000-8000-000000000001',
  '2037-05-10 18:00:00+00',
  'partner_grid'
);

insert into public.groups (
  id, city_id, venue_id, room_id, session_id, starts_at,
  total_spots, minimum_spots, price_cents, created_by
) values (
  'a2400000-0000-4000-8000-000000000001', 'curitiba',
  'a2100000-0000-4000-8000-000000000001',
  'a2200000-0000-4000-8000-000000000001',
  'a2300000-0000-4000-8000-000000000001',
  '2037-05-10 18:00:00+00', 4, 2, 9000,
  'a2000000-0000-4000-8000-000000000001'
);

insert into public.group_members (group_id, user_id, display_name, is_creator, payment_status)
values
  (
    'a2400000-0000-4000-8000-000000000001',
    'a2000000-0000-4000-8000-000000000001',
    'Dora Exclusao', true, 'pending'
  ),
  (
    'a2400000-0000-4000-8000-000000000001',
    'a2000000-0000-4000-8000-000000000002',
    'Elias Exclusao', false, 'pending'
  ),
  (
    'a2400000-0000-4000-8000-000000000001',
    'a2000000-0000-4000-8000-000000000005',
    'Fabio Exclusao', false, 'pending'
  );

-- Dora denuncia Elias. Elias denuncia Dora.
select set_config('request.jwt.claim.sub', 'a2000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claim.aal', 'aal1', true);
set local role authenticated;
select public.report_user(
  'a2000000-0000-4000-8000-000000000002',
  'a2400000-0000-4000-8000-000000000001',
  'Texto da denuncia de Dora'
);
reset role;

select set_config('request.jwt.claim.sub', 'a2000000-0000-4000-8000-000000000002', true);
set local role authenticated;
select public.report_user(
  'a2000000-0000-4000-8000-000000000001',
  'a2400000-0000-4000-8000-000000000001',
  'Texto da denuncia de Elias'
);
reset role;

-- Sessão futura barra a exclusão. A vaga sai antes, sem mexer na denúncia.
update public.group_members
set attendance = 'cancelled'
where group_id = 'a2400000-0000-4000-8000-000000000001'
  and user_id in (
    'a2000000-0000-4000-8000-000000000001',
    'a2000000-0000-4000-8000-000000000002'
  );

-- Quem denunciou exclui a conta. A denúncia e o texto ficam.
select set_config('request.jwt.claim.sub', 'a2000000-0000-4000-8000-000000000001', true);
set local role authenticated;
select public.delete_my_account('EXCLUIR');
reset role;

do $$
declare
  v_reason text;
  v_reporter uuid;
  v_target uuid;
begin
  select reason, reporter_id, target_id
    into v_reason, v_reporter, v_target
  from public.user_reports
  where reporter_id = 'a2000000-0000-4000-8000-000000000001'
    and target_id = 'a2000000-0000-4000-8000-000000000002';
  if v_reason is distinct from 'Texto da denuncia de Dora'
     or v_reporter is distinct from 'a2000000-0000-4000-8000-000000000001'
     or v_target is distinct from 'a2000000-0000-4000-8000-000000000002'
  then
    raise exception 'exclusao de quem denunciou alterou a denuncia';
  end if;

  select reason into v_reason
  from public.user_reports
  where reporter_id = 'a2000000-0000-4000-8000-000000000002'
    and target_id = 'a2000000-0000-4000-8000-000000000001';
  if v_reason is distinct from 'Texto da denuncia de Elias' then
    raise exception 'exclusao de quem denunciou alterou a denuncia contra ela';
  end if;
end
$$;

-- Usuário comum não lê as denúncias depois da exclusão.
select set_config('request.jwt.claim.sub', 'a2000000-0000-4000-8000-000000000005', true);
set local role authenticated;
do $$
declare
  v_count integer;
begin
  begin
    select count(*) into v_count from public.user_reports;
    if v_count <> 0 then
      raise exception 'usuario comum leu denuncia depois da exclusao';
    end if;
  exception
    when insufficient_privilege then
      null;
  end;
  begin
    perform public.admin_list_user_reports();
    raise exception 'usuario comum abriu a fila';
  exception
    when others then
      if sqlerrm <> 'not admin' then
        raise;
      end if;
  end;
end
$$;
reset role;

-- Quem foi denunciado também exclui a conta. As duas denúncias ficam.
select set_config('request.jwt.claim.sub', 'a2000000-0000-4000-8000-000000000002', true);
set local role authenticated;
select public.delete_my_account('EXCLUIR');
reset role;

do $$
declare
  v_count integer;
begin
  select count(*) into v_count
  from public.user_reports
  where group_id = 'a2400000-0000-4000-8000-000000000001'
    and reason in ('Texto da denuncia de Dora', 'Texto da denuncia de Elias');
  if v_count <> 2 then
    raise exception 'exclusao de quem foi denunciado apagou denuncia';
  end if;
end
$$;

-- Admin com aal2 ainda lê o texto. Sem aal2, não.
select set_config('request.jwt.claim.sub', 'a2000000-0000-4000-8000-000000000004', true);
select set_config('request.jwt.claim.aal', 'aal1', true);
set local role authenticated;
do $$
begin
  begin
    perform public.admin_list_user_reports();
    raise exception 'admin aal1 leu denuncia depois da exclusao';
  exception
    when others then
      if sqlerrm <> 'mfa obrigatorio' then
        raise;
      end if;
  end;
end
$$;
reset role;

select set_config('request.jwt.claim.aal', 'aal2', true);
set local role authenticated;
do $$
declare
  v_count integer;
begin
  select count(*) into v_count
  from public.admin_list_user_reports()
  where reason in ('Texto da denuncia de Dora', 'Texto da denuncia de Elias');
  if v_count <> 2 then
    raise exception 'fila aal2 perdeu denuncia depois da exclusao';
  end if;
end
$$;
reset role;

-- A denúncia não aponta para auth.users. A exclusão do login, suave ou
-- dura, não pode ser barrada por user_reports nem apagar o texto.
-- Outras chaves antigas, como groups.created_by, continuam como estão.
do $$
declare
  v_count integer;
  v_msg text;
begin
  if exists (
    select 1
    from pg_constraint
    where conrelid = 'public.user_reports'::regclass
      and contype = 'f'
      and confrelid = 'auth.users'::regclass
  ) then
    raise exception 'user_reports ainda aponta para auth.users';
  end if;

  begin
    delete from auth.users
    where id = 'a2000000-0000-4000-8000-000000000001';
  exception
    when foreign_key_violation then
      get stacked diagnostics v_msg = pg_exception_detail;
      if v_msg like '%user_reports%' then
        raise exception 'denuncia barrou a exclusao em auth.users: %', v_msg;
      end if;
  end;

  select count(*) into v_count
  from public.user_reports
  where reason in ('Texto da denuncia de Dora', 'Texto da denuncia de Elias');
  if v_count <> 2 then
    raise exception 'tentar apagar auth.users mexeu nas denuncias';
  end if;
  if has_table_privilege('authenticated', 'public.user_reports', 'select')
     or has_table_privilege('bot_readonly', 'public.user_reports', 'select')
  then
    raise exception 'user_reports voltou a ser legivel';
  end if;
end
$$;

rollback;
