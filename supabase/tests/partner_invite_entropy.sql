-- Códigos de convite de casa com entropia. Desfaz no fim.

\set ON_ERROR_STOP on

begin;

-- Permissões: só admin com aal2 cria e lista. O código não sai para anon.
do $$
begin
  if has_function_privilege('anon', 'public.admin_list_partner_invites()', 'execute')
    or has_function_privilege('anon', 'public.admin_create_partner_invite(text,text,text,text)', 'execute')
    or has_function_privilege('authenticated', 'private.partner_invite_code(text)', 'execute')
    or has_function_privilege('authenticated', 'private.rotate_active_partner_invite_codes()', 'execute')
    or not has_function_privilege('authenticated', 'public.admin_list_partner_invites()', 'execute')
    or not has_function_privilege('authenticated', 'public.admin_create_partner_invite(text,text,text,text)', 'execute')
  then
    raise exception 'permissão errada nas funções de convite';
  end if;
end
$$;

-- A função de código gera sufixo base32 com pelo menos 10 caracteres.
do $$
declare
  a text;
  b text;
  sufixo text;
begin
  a := private.partner_invite_code(null);
  b := private.partner_invite_code('ninja-cwb');
  if a is null or char_length(a) < 10 or a !~ '^[a-z2-7]+$' then
    raise exception 'código sem prefixo fora do formato';
  end if;
  if b !~ '^ninja-cwb-[a-z2-7]{10,}$' then
    raise exception 'código com prefixo fora do formato';
  end if;
  sufixo := substr(b, length('ninja-cwb-') + 1);
  if char_length(sufixo) < 10 then
    raise exception 'sufixo curto demais';
  end if;
  if a = b or private.partner_invite_code('ninja-cwb') = b then
    raise exception 'código repetido';
  end if;
  -- O prefixo ilegível é recusado ou sanitizado: não entra caractere fora do alfabeto.
  if private.partner_invite_code('NINJA CWB!') !~ '^ninja-cwb-[a-z2-7]{10,}$'
     and private.partner_invite_code('NINJA CWB!') !~ '^[a-z2-7]{10,}$' then
    raise exception 'prefixo não foi sanitizado';
  end if;
end
$$;

insert into auth.users (id, email, raw_user_meta_data) values
  ('ce000000-0000-4000-8000-000000000001', 'admin-ce@example.com', '{"display_name":"Admin CE"}'),
  ('ce000000-0000-4000-8000-000000000002', 'casa-ce@example.com', '{"display_name":"Casa CE"}');

-- Marca o admin como nas outras suítes.
insert into public.admins (user_id) values ('ce000000-0000-4000-8000-000000000001')
on conflict do nothing;

-- Jogador autenticado não lista nem cria.
select set_config('request.jwt.claim.sub', 'ce000000-0000-4000-8000-000000000002', true);
select set_config('request.jwt.claim.aal', 'aal1', true);
set local role authenticated;
do $$
begin
  begin
    perform public.admin_list_partner_invites();
    raise exception 'jogador listou convites' using errcode = 'XX000';
  exception when insufficient_privilege then null;
    when sqlstate '42501' then null;
  end;
  begin
    perform public.admin_create_partner_invite('Casa Teste', 'curitiba', null, 'teste');
    raise exception 'jogador criou convite' using errcode = 'XX000';
  exception when insufficient_privilege then null;
    when sqlstate '42501' then null;
  end;
end
$$;
reset role;

-- Admin sem aal2 também não.
select set_config('request.jwt.claim.sub', 'ce000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claim.aal', 'aal1', true);
set local role authenticated;
do $$
begin
  begin
    perform public.admin_list_partner_invites();
    raise exception 'admin sem mfa listou' using errcode = 'XX000';
  exception when sqlstate '42501' then null;
  end;
end
$$;
reset role;

-- Admin com aal2 cria, vê o código (só nesta resposta) e a lista.
select set_config('request.jwt.claim.sub', 'ce000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claim.aal', 'aal2', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
set local role authenticated;

do $$
declare
  v jsonb;
  v_code text;
  v_id uuid;
  v_list jsonb;
begin
  v := public.admin_create_partner_invite('Casa Nova', 'curitiba', 'Selo', 'casa-nova');
  v_code := v ->> 'code';
  v_id := (v ->> 'id')::uuid;
  if v_code !~ '^casa-nova-[a-z2-7]{10,}$' then
    raise exception 'criação com prefixo fora do formato';
  end if;
  if v ->> 'label' <> 'Casa Nova' or v ->> 'city_id' <> 'curitiba' then
    raise exception 'criação perdeu o rótulo ou a cidade';
  end if;
  v_list := public.admin_list_partner_invites();
  if not exists (
    select 1 from jsonb_array_elements(v_list) e
    where e ->> 'id' = v_id::text and e ->> 'code' = v_code
  ) then
    raise exception 'lista do admin não trouxe o convite novo';
  end if;
end
$$;
reset role;

-- Rotação: o código curto ativo deixa de valer; o id permanece; o novo passa no check.
reset role;
insert into public.partner_invites (id, code, label, city_id, badge, active)
values (
  'ce100000-0000-4000-8000-000000000001',
  'curto-xyz', 'Casa Curta', 'curitiba', null, true
);

-- O convite inativo curto não é tocado.
insert into public.partner_invites (id, code, label, city_id, active)
values (
  'ce100000-0000-4000-8000-000000000002',
  'velho-off', 'Casa Inativa', 'curitiba', false
);

select private.rotate_active_partner_invite_codes();

do $$
declare
  v_new text;
begin
  select code into v_new
  from public.partner_invites
  where id = 'ce100000-0000-4000-8000-000000000001';
  if v_new = 'curto-xyz' or v_new !~ '^[a-z0-9]+(-[a-z0-9]+)*-[a-z2-7]{10,}$' then
    raise exception 'rotação não trocou o código ativo';
  end if;
  if exists (select 1 from public.partner_invites where code = 'curto-xyz' and active) then
    raise exception 'código curto ativo ainda vale';
  end if;
  if (select code from public.partner_invites
      where id = 'ce100000-0000-4000-8000-000000000002') <> 'velho-off' then
    raise exception 'convite inativo foi rotacionado';
  end if;

  -- O jogador confere o código novo pelo RPC (não pela tabela).
  perform set_config('request.jwt.claim.sub', 'ce000000-0000-4000-8000-000000000002', true);
  perform set_config('request.jwt.claim.aal', 'aal1', true);
  set local role authenticated;
  if (select valid from public.check_partner_invite('curto-xyz')) then
    raise exception 'código antigo ainda passa no check';
  end if;
  if not (select valid from public.check_partner_invite(v_new))
     or (select invite_id from public.check_partner_invite(v_new))
        is distinct from 'ce100000-0000-4000-8000-000000000001'::uuid then
    raise exception 'código novo não passa no check';
  end if;
end
$$;

rollback;
