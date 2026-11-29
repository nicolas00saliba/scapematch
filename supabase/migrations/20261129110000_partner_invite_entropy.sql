-- Convites de parceira com código aleatório.
--
-- O código deixou de ser uma palavra escolhida à mão (curta e previsível).
-- A função private.partner_invite_code monta um prefixo legível opcional e
-- um sufixo de 12 caracteres base32 tirados de gen_random_bytes.
-- admin_create_partner_invite e a rotação dos convites ativos usam essa
-- função. Só o admin com MFA (aal2) cria e vê os códigos, pela tela do
-- Admin. Nada aqui escreve o código em NOTICE, log ou audit detalhado.
--
-- A rotação no fim desta migration troca os códigos ativos existentes
-- (entre eles o convite-semente do ambiente). Os antigos deixam de valer.
-- Depois de aplicar em produção, o Nícolas reenvia os códigos novos às
-- casas, lendo-os no Admin. Não aplique esta migration agora.

alter table public.partner_invites
  add column if not exists code_prefix text;

alter table public.partner_invites
  drop constraint if exists partner_invites_code_prefix_check;

alter table public.partner_invites
  add constraint partner_invites_code_prefix_check
  check (
    code_prefix is null
    or (
      code_prefix ~ '^[a-z0-9]+(-[a-z0-9]+)*$'
      and char_length(code_prefix) between 1 and 27
    )
  );

create or replace function private.random_base32(p_chars integer)
returns text
language plpgsql
volatile
set search_path = ''
as $$
declare
  v_bytes bytea;
  v_abc constant text := 'abcdefghijklmnopqrstuvwxyz234567';
  v_out text := '';
  v_i integer;
begin
  if p_chars is null or p_chars < 10 or p_chars > 32 then
    raise exception 'tamanho invalido' using errcode = '22023';
  end if;
  -- 256 é múltiplo de 32: cada byte cai num símbolo de 5 bits, sem viés.
  v_bytes := extensions.gen_random_bytes(p_chars);
  for v_i in 0 .. p_chars - 1 loop
    v_out := v_out || substr(v_abc, (get_byte(v_bytes, v_i) % 32) + 1, 1);
  end loop;
  return v_out;
end;
$$;

revoke all on function private.random_base32(integer)
  from public, anon, authenticated;

create or replace function private.normalize_invite_prefix(p_prefix text)
returns text
language plpgsql
immutable
set search_path = ''
as $$
declare
  v text;
begin
  v := pg_catalog.lower(pg_catalog.btrim(coalesce(p_prefix, '')));
  v := pg_catalog.regexp_replace(v, '[^a-z0-9]+', '-', 'g');
  v := pg_catalog.regexp_replace(v, '^-+|-+$', '', 'g');
  v := pg_catalog.regexp_replace(v, '-{2,}', '-', 'g');
  if v = '' then
    return null;
  end if;
  if pg_catalog.char_length(v) > 27 then
    v := pg_catalog.left(v, 27);
    v := pg_catalog.regexp_replace(v, '-+$', '');
  end if;
  if v = '' or v !~ '^[a-z0-9]+(-[a-z0-9]+)*$' then
    return null;
  end if;
  return v;
end;
$$;

revoke all on function private.normalize_invite_prefix(text)
  from public, anon, authenticated;

create or replace function private.partner_invite_code(p_prefix text)
returns text
language plpgsql
volatile
set search_path = ''
as $$
declare
  v_prefix text := private.normalize_invite_prefix(p_prefix);
  v_suffix text := private.random_base32(12);
begin
  if v_prefix is null then
    return v_suffix;
  end if;
  return v_prefix || '-' || v_suffix;
end;
$$;

revoke all on function private.partner_invite_code(text)
  from public, anon, authenticated;

create or replace function private.rotate_active_partner_invite_codes()
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  r record;
  v_code text;
  v_prefix text;
  v_try integer;
begin
  for r in
    select i.id, i.code, i.code_prefix
    from public.partner_invites i
    where i.active
    for update
  loop
    v_prefix := coalesce(
      r.code_prefix,
      case
        when pg_catalog.char_length(r.code) <= 27
          and r.code ~ '^[a-z0-9]+(-[a-z0-9]+)*$'
        then r.code
      end
    );
    if r.code_prefix is null and v_prefix is not null then
      update public.partner_invites
      set code_prefix = v_prefix
      where id = r.id;
    end if;
    v_try := 0;
    loop
      v_try := v_try + 1;
      v_code := private.partner_invite_code(v_prefix);
      if v_code is distinct from r.code
        and not exists (
          select 1 from public.partner_invites x where x.code = v_code
        )
      then
        update public.partner_invites
        set code = v_code
        where id = r.id;
        exit;
      end if;
      if v_try >= 8 then
        raise exception 'nao foi possivel girar o convite'
          using errcode = 'P0001';
      end if;
    end loop;
  end loop;
end;
$$;

revoke all on function private.rotate_active_partner_invite_codes()
  from public, anon, authenticated, service_role;

create or replace function public.admin_list_partner_invites()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform private.admin_require();
  return coalesce((
    select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'id', i.id,
      'code', i.code,
      'code_prefix', i.code_prefix,
      'label', i.label,
      'city_id', i.city_id,
      'badge', i.badge,
      'active', i.active,
      'created_at', i.created_at
    ) order by i.created_at)
    from public.partner_invites i
  ), '[]'::jsonb);
end;
$$;

comment on function public.admin_list_partner_invites() is
  'Lista os convites de casa, inclusive o código. Só o admin com MFA.';

revoke all on function public.admin_list_partner_invites() from public, anon;
grant execute on function public.admin_list_partner_invites() to authenticated;

create or replace function public.admin_create_partner_invite(
  p_label text,
  p_city_id text,
  p_badge text,
  p_prefix text
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor uuid;
  v_prefix text := private.normalize_invite_prefix(p_prefix);
  v_label text := pg_catalog.btrim(coalesce(p_label, ''));
  v_badge text := nullif(pg_catalog.btrim(coalesce(p_badge, '')), '');
  v_code text;
  v_try integer := 0;
  v_id uuid;
begin
  v_actor := private.admin_require();
  if pg_catalog.char_length(v_label) < 2 or pg_catalog.char_length(v_label) > 80 then
    raise exception 'label_invalido' using errcode = '22023';
  end if;
  if not exists (select 1 from public.cities c where c.id = p_city_id) then
    raise exception 'cidade invalida' using errcode = '22023';
  end if;
  loop
    v_try := v_try + 1;
    v_code := private.partner_invite_code(v_prefix);
    begin
      insert into public.partner_invites (
        code, code_prefix, label, city_id, badge, active
      ) values (
        v_code, v_prefix, v_label, p_city_id, v_badge, true
      )
      returning id into v_id;
      exit;
    exception when unique_violation then
      if v_try >= 8 then
        raise exception 'nao foi possivel criar o convite' using errcode = 'P0001';
      end if;
    end;
  end loop;
  -- Auditoria sem o código (o código só aparece na resposta, na tela do Admin).
  perform private.admin_audit(
    v_actor,
    'create_partner_invite',
    'partner_invites',
    v_id::text,
    null,
    pg_catalog.jsonb_build_object(
      'label', v_label,
      'city_id', p_city_id,
      'has_prefix', v_prefix is not null
    )
  );
  return pg_catalog.jsonb_build_object(
    'id', v_id::text,
    'code', v_code,
    'code_prefix', v_prefix,
    'label', v_label,
    'city_id', p_city_id,
    'badge', v_badge,
    'active', true
  );
end;
$$;

comment on function public.admin_create_partner_invite(text, text, text, text) is
  'Cria um convite de casa com código aleatório. Só o admin com MFA. A resposta traz o código para a tela; a auditoria não grava o código.';

revoke all on function public.admin_create_partner_invite(text, text, text, text)
  from public, anon;
grant execute on function public.admin_create_partner_invite(text, text, text, text)
  to authenticated;

-- Semente e quaisquer outros convites ativos: guarda o código atual como
-- prefixo legível (se couber) e troca o código. Os antigos deixam de valer.
update public.partner_invites
set code_prefix = code
where active
  and code_prefix is null
  and pg_catalog.char_length(code) <= 27
  and code ~ '^[a-z0-9]+(-[a-z0-9]+)*$';

select private.rotate_active_partner_invite_codes();
