-- Convites de parceiro: a tabela fecha para anon e para quem não é admin
-- aal2, e o cadastro (já logado) valida um código por vez pela função
-- check_partner_invite, com no máximo 10 erros por hora por conta.
-- Desfaz no fim.

\set ON_ERROR_STOP on

begin;

insert into auth.users (id, email, raw_user_meta_data) values
  ('c0de0000-0000-4000-8000-000000000001', 'convite-dono@example.com', '{"display_name":"Dono Convite"}'),
  ('c0de0000-0000-4000-8000-000000000003', 'convite-outro@example.com', '{"display_name":"Outro Dono"}'),
  ('c0de0000-0000-4000-8000-000000000002', 'convite-admin@example.com', '{"display_name":"Admin Convite"}');
insert into public.admins (user_id)
values ('c0de0000-0000-4000-8000-000000000002');

insert into public.partner_invites (code, label, city_id, badge, active)
values ('convite-fechado', 'Convite fechado', 'curitiba', 'Selo Fechado', false);

-- O código-semente foi rotacionado pela migration de entropia.
-- Guardamos o valor atual sem imprimir no log.
select set_config(
  'test.partner_seed_code',
  (
    select i.code
    from public.partner_invites i
    where i.active
      and coalesce(i.code_prefix, i.code) = 'ninja-cwb'
    limit 1
  ),
  true
);
do $$
begin
  if current_setting('test.partner_seed_code', true) is null
    or current_setting('test.partner_seed_code', true) = ''
  then
    raise exception 'não achei o convite-semente ativo';
  end if;
end
$$;

-- A função existe do jeito certo.
do $$
declare
  v_def record;
begin
  select p.prosecdef, p.proconfig, p.provolatile
    into v_def
  from pg_proc p
  where p.oid = to_regprocedure('public.check_partner_invite(text)');
  if v_def is null then
    raise exception 'check_partner_invite não existe';
  end if;
  if not v_def.prosecdef then
    raise exception 'check_partner_invite não é security definer';
  end if;
  if 'search_path=""' <> all (v_def.proconfig) then
    raise exception 'check_partner_invite sem search_path fixo';
  end if;
  if has_function_privilege('public', 'public.check_partner_invite(text)', 'execute') then
    raise exception 'public executa check_partner_invite pelo grant padrão';
  end if;
  if has_function_privilege('anon', 'public.check_partner_invite(text)', 'execute') then
    raise exception 'anon executa check_partner_invite';
  end if;
  if not has_function_privilege('authenticated', 'public.check_partner_invite(text)', 'execute') then
    raise exception 'authenticated precisa executar check_partner_invite';
  end if;
  if has_table_privilege('authenticated', 'private.partner_invite_failures', 'select')
    or has_table_privilege('anon', 'private.partner_invite_failures', 'select')
  then
    raise exception 'a tabela de tentativas está aberta';
  end if;
  if has_table_privilege('anon', 'public.partner_invites', 'select') then
    raise exception 'anon ainda tem select em partner_invites';
  end if;
end
$$;

-- Anon: a tabela não abre e a função não executa.
set local role anon;

do $$
begin
  begin
    perform 1 from public.partner_invites;
    raise exception 'anon listou convites';
  exception
    when insufficient_privilege then null;
  end;
  begin
    perform * from public.check_partner_invite('qualquer-codigo');
    raise exception 'anon executou check_partner_invite';
  exception
    when insufficient_privilege then null;
  end;
end
$$;

reset role;

-- Dono aal1: não lista; valida um código por vez e cadastra a casa com o convite.
select set_config(
  'request.jwt.claim.sub',
  'c0de0000-0000-4000-8000-000000000001',
  true
);
select set_config('request.jwt.claim.aal', 'aal1', true);
set local role authenticated;

do $$
declare
  v_row record;
  v_rows integer;
  v_badge text;
begin
  if exists (select 1 from public.partner_invites) then
    raise exception 'dono listou convites';
  end if;

  select * into v_row from public.check_partner_invite(current_setting('test.partner_seed_code'));
  if not v_row.valid or v_row.badge is distinct from 'Parceira Fundadora'
    or v_row.invite_id is null
  then
    raise exception 'código ativo não valeu: %', v_row;
  end if;

  select * into v_row from public.check_partner_invite(
    '  ' || upper(current_setting('test.partner_seed_code')) || ' ');

  if not v_row.valid then
    raise exception 'código com caixa e espaço não normalizou';
  end if;

  select count(*) into v_rows from public.check_partner_invite(current_setting('test.partner_seed_code'));
  if v_rows <> 1 then
    raise exception 'a função devolveu % linhas, esperava uma', v_rows;
  end if;

  select * into v_row from public.check_partner_invite('convite-fechado');
  if v_row.valid or v_row.badge is not null or v_row.invite_id is not null then
    raise exception 'convite inativo valeu ou vazou o selo: %', v_row;
  end if;

  select * into v_row from public.check_partner_invite('nao-existe');
  if v_row.valid or v_row.badge is not null or v_row.invite_id is not null then
    raise exception 'código inexistente valeu: %', v_row;
  end if;

  select * into v_row from public.check_partner_invite(null);
  if v_row.valid then raise exception 'código nulo valeu'; end if;
  select * into v_row from public.check_partner_invite('');
  if v_row.valid then raise exception 'código vazio valeu'; end if;
  select * into v_row from public.check_partner_invite('%');
  if v_row.valid then raise exception 'curinga valeu'; end if;
  select * into v_row from public.check_partner_invite(repeat('a', 5000));
  if v_row.valid then raise exception 'código gigante valeu'; end if;

  -- Os 6 erros acima ainda deixam passar. Código certo continua valendo.
  select * into v_row from public.check_partner_invite(current_setting('test.partner_seed_code'));
  if not v_row.valid then
    raise exception 'código certo não valeu antes do limite';
  end if;

  select * into v_row from public.check_partner_invite(current_setting('test.partner_seed_code'));
  select * into v_row from public.check_partner_invite(current_setting('test.partner_seed_code'));
  select * into v_row from public.check_partner_invite(current_setting('test.partner_seed_code'));
  select * into v_row from public.check_partner_invite(current_setting('test.partner_seed_code'));
  if not v_row.valid then
    raise exception 'acertos não podem gastar a cota';
  end if;

  insert into public.venues (
    owner_id, city_id, name, neighborhood, street_address, address_number,
    postal_code, income_value, document_kind, document_number, phone,
    invite_id
  ) values (
    'c0de0000-0000-4000-8000-000000000001', 'curitiba', 'Casa Convidada',
    'Centro', 'Rua Convite', '1', '80020010', 5000, 'cnpj',
    '63000000000101', '41988880101', v_row.invite_id
  );
  select badge into v_badge
  from public.venues
  where name = 'Casa Convidada';
  if v_badge is distinct from 'Parceira Fundadora' then
    raise exception 'a casa não levou o selo do convite: %', v_badge;
  end if;

  begin
    insert into public.venues (
      owner_id, city_id, name, neighborhood, street_address, address_number,
      postal_code, income_value, document_kind, document_number, phone,
      invite_id
    ) values (
      'c0de0000-0000-4000-8000-000000000001', 'curitiba', 'Casa Sem Convite',
      'Centro', 'Rua Convite', '2', '80020010', 5000, 'cnpj',
      '63000000000202', '41988880202',
      'c0de0000-0000-4000-8000-0000000000ff'
    );
    raise exception 'convite inventado passou';
  exception
    when sqlstate 'P0002' then null;
  end;

  begin
    perform 1 from private.partner_invite_failures;
    raise exception 'dono leu a tabela de tentativas';
  exception
    when insufficient_privilege then null;
  end;
end
$$;

reset role;

-- Limite: 10 erros na última hora travam a conta, até para código certo.
-- Erros de mais de uma hora não contam. Outra conta não é afetada.
do $$
declare
  v_count integer;
begin
  select count(*) into v_count
  from private.partner_invite_failures
  where user_id = 'c0de0000-0000-4000-8000-000000000001';
  if v_count <> 6 then
    raise exception 'esperava 6 erros gravados, achei %', v_count;
  end if;
  update private.partner_invite_failures
  set created_at = now() - interval '2 hours'
  where user_id = 'c0de0000-0000-4000-8000-000000000001';
end
$$;

select set_config(
  'request.jwt.claim.sub',
  'c0de0000-0000-4000-8000-000000000001',
  true
);
set local role authenticated;

do $$
declare
  v_row record;
  v_denied text;
begin
  -- 6 erros antigos mais 9 novos: ainda abaixo de 10 na última hora.
  for i in 1..9 loop
    select * into v_row from public.check_partner_invite('errado-' || i);
    if v_row.valid then raise exception 'código errado valeu'; end if;
  end loop;
  select * into v_row from public.check_partner_invite(current_setting('test.partner_seed_code'));
  if not v_row.valid then
    raise exception 'com 9 erros na hora o código certo deveria valer';
  end if;

  -- O décimo erro fecha a porta.
  select * into v_row from public.check_partner_invite('errado-10');
  begin
    perform * from public.check_partner_invite(current_setting('test.partner_seed_code'));
    raise exception 'passou do limite de tentativas';
  exception
    when sqlstate 'P0001' then
      get stacked diagnostics v_denied = message_text;
      if v_denied <> 'too_many_attempts' then
        raise exception 'erro do limite inesperado: %', v_denied;
      end if;
  end;
end
$$;

reset role;

select set_config(
  'request.jwt.claim.sub',
  'c0de0000-0000-4000-8000-000000000003',
  true
);
set local role authenticated;

do $$
declare
  v_row record;
begin
  select * into v_row from public.check_partner_invite(current_setting('test.partner_seed_code'));
  if not v_row.valid then
    raise exception 'o limite de uma conta travou outra';
  end if;
end
$$;

reset role;

-- Admin em aal2 continua lendo a tabela inteira.
select set_config(
  'request.jwt.claim.sub',
  'c0de0000-0000-4000-8000-000000000002',
  true
);
select set_config('request.jwt.claim.aal', 'aal2', true);
set local role authenticated;

do $$
begin
  if not exists (
    select 1 from public.partner_invites where code = 'convite-fechado'
  ) or not exists (
    select 1 from public.partner_invites
    where code = current_setting('test.partner_seed_code')
  ) then
    raise exception 'admin aal2 não leu os convites';
  end if;
end
$$;

reset role;

-- Admin em aal1 não lê.
select set_config('request.jwt.claim.aal', 'aal1', true);
set local role authenticated;

do $$
begin
  if exists (select 1 from public.partner_invites) then
    raise exception 'admin aal1 listou convites';
  end if;
end
$$;

reset role;

rollback;
