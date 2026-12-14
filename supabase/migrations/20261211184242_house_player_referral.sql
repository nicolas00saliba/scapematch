-- Indicação de casa por uma pessoa.
-- Padrão definitivo: 5% da parte da EscapeMatch, por 12 meses.
-- O Admin pode mudar. O texto público diz que valores e prazos podem mudar.

create table public.house_referral_settings (
  id integer primary key default 1 check (id = 1),
  rate_bps integer not null default 500 check (rate_bps between 0 and 2000),
  source text not null default 'platform' check (source in ('platform', 'venue')),
  term_mode text not null default 'months' check (term_mode in ('months', 'while_active')),
  term_months integer not null default 12 check (term_months between 1 and 120),
  updated_at timestamptz not null default pg_catalog.now()
);

comment on table public.house_referral_settings is
  'Padrão definitivo: 5% (500 bps) da parte da EscapeMatch (source platform), por 12 meses. O Admin pode mudar.';

insert into public.house_referral_settings (id) values (1)
on conflict (id) do nothing;

revoke all on table public.house_referral_settings
  from public, anon, authenticated;

alter table public.house_referral_settings enable row level security;

create table public.house_referrers (
  id uuid primary key default gen_random_uuid(),
  user_id uuid unique references auth.users (id) on delete cascade,
  display_name text not null check (char_length(display_name) between 2 and 80),
  code text not null unique check (code ~ '^[A-Z0-9]{6,12}$'),
  payout_kind text not null default 'points' check (payout_kind in ('points', 'pix')),
  created_at timestamptz not null default pg_catalog.now()
);

create table public.house_referrer_payout_details (
  referrer_id uuid primary key references public.house_referrers (id) on delete cascade,
  pix_key text not null,
  holder_name text not null,
  holder_document_hash text,
  holder_document_last4 text,
  updated_at timestamptz not null default pg_catalog.now(),
  check (
    holder_document_last4 is null
    or holder_document_last4 ~ '^[0-9]{4}$'
  )
);

comment on table public.house_referrer_payout_details is
  'Chave Pix de quem recebe em dinheiro. O documento fica só como hash e os quatro últimos dígitos: a fila do Admin não paga sozinha e não mostra o número.';

comment on column public.house_referrer_payout_details.holder_document_hash is
  'SHA-256 do documento normalizado. A aprovação manual não precisa do número completo.';

revoke all on table public.house_referrer_payout_details
  from public, anon, authenticated, bot_readonly;

alter table public.house_referrer_payout_details enable row level security;

create table public.house_referrals (
  id uuid primary key default gen_random_uuid(),
  referrer_id uuid not null references public.house_referrers (id),
  venue_id uuid not null references public.venues (id),
  status text not null default 'pending' check (status in ('pending', 'confirmed', 'rejected')),
  created_at timestamptz not null default pg_catalog.now(),
  confirmed_at timestamptz,
  confirmed_by uuid
);

create unique index house_referrals_one_confirmed
  on public.house_referrals (venue_id)
  where status = 'confirmed';

create unique index house_referrals_referrer_venue
  on public.house_referrals (referrer_id, venue_id);

create table public.house_referral_commissions (
  id uuid primary key default gen_random_uuid(),
  referral_id uuid not null references public.house_referrals (id),
  source_id text not null,
  basis_cents integer not null,
  amount_cents integer not null,
  kind text not null check (kind in ('accrual', 'reversal')),
  payout_status text not null default 'open'
    check (payout_status in ('open', 'approved_to_pay', 'points_credited', 'void')),
  created_at timestamptz not null default pg_catalog.now(),
  unique (referral_id, source_id, kind)
);

create table public.house_referral_emails (
  id uuid primary key default gen_random_uuid(),
  referrer_id uuid not null references public.house_referrers (id) on delete cascade,
  kind text not null check (kind in ('joined', 'commission', 'monthly')),
  subject text not null,
  body text not null,
  created_at timestamptz not null default pg_catalog.now(),
  sent_at timestamptz
);

comment on table public.house_referral_emails is
  'Fila para o mesmo envio Resend das outras mensagens da casa. O e-mail fica no auth.users.';

revoke all on table public.house_referral_emails
  from public, anon, authenticated, bot_readonly;
revoke all on table public.house_referrals from public, anon, authenticated;
revoke all on table public.house_referral_commissions from public, anon, authenticated;
revoke all on table public.house_referrers from public, anon, authenticated;

alter table public.house_referrals enable row level security;
alter table public.house_referral_commissions enable row level security;
alter table public.house_referrers enable row level security;
alter table public.house_referral_emails enable row level security;

create or replace function private.house_referral_code()
returns text
language sql
volatile
set search_path = ''
as $$
  select upper(substr(encode(extensions.gen_random_bytes(6), 'hex'), 1, 8));
$$;

create or replace function public.ensure_house_referrer(p_name text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_row public.house_referrers%rowtype;
  v_code text;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if char_length(pg_catalog.btrim(coalesce(p_name, ''))) < 2 then
    raise exception 'nome invalido' using errcode = '22023';
  end if;
  select * into v_row from public.house_referrers where user_id = v_uid;
  if not found then
    v_code := private.house_referral_code();
    insert into public.house_referrers (user_id, display_name, code)
    values (v_uid, pg_catalog.btrim(p_name), v_code)
    returning * into v_row;
  end if;
  return pg_catalog.jsonb_build_object(
    'code', v_row.code,
    'display_name', v_row.display_name,
    'payout_kind', v_row.payout_kind
  );
end;
$$;

revoke all on function public.ensure_house_referrer(text) from public;
grant execute on function public.ensure_house_referrer(text) to authenticated;

create or replace function public.my_house_referral_panel()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_row public.house_referrers%rowtype;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  select * into v_row from public.house_referrers where user_id = v_uid;
  if not found then
    return pg_catalog.jsonb_build_object('code', null);
  end if;
  return pg_catalog.jsonb_build_object(
    'code', v_row.code,
    'display_name', v_row.display_name,
    'payout_kind', v_row.payout_kind,
    'commission_cents', coalesce((
      select sum(commission.amount_cents)
      from public.house_referral_commissions commission
      join public.house_referrals referral on referral.id = commission.referral_id
      where referral.referrer_id = v_row.id
        and commission.kind = 'accrual'
        and commission.payout_status <> 'void'
    ), 0),
    'houses', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'name', venue.name,
        'status', referral.status
      ) order by venue.name)
      from public.house_referrals referral
      join public.venues venue on venue.id = referral.venue_id
      where referral.referrer_id = v_row.id
    ), '[]'::jsonb)
  );
end;
$$;

revoke all on function public.my_house_referral_panel() from public;
grant execute on function public.my_house_referral_panel() to authenticated;

create or replace function private.house_referral_pix_ok(p_key text)
returns boolean
language plpgsql
immutable
set search_path = ''
as $$
declare
  v text := pg_catalog.btrim(coalesce(p_key, ''));
  v_digits text;
begin
  if v = '' or char_length(v) > 77 then
    return false;
  end if;
  if v ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    return true;
  end if;
  if v ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    return true;
  end if;
  v_digits := pg_catalog.regexp_replace(v, '\D', '', 'g');
  if v_digits ~ '^[0-9]{11}$' or v_digits ~ '^[0-9]{14}$' then
    return char_length(v) <= 18;
  end if;
  if v ~ '^\+[0-9]{12,15}$' then
    return true;
  end if;
  return false;
end;
$$;

revoke all on function private.house_referral_pix_ok(text)
  from public, anon, authenticated;

create or replace function public.set_house_referrer_payout(
  p_kind text,
  p_pix_key text default null,
  p_holder_name text default null,
  p_holder_document text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_id uuid;
  v_digits text;
  v_hash text;
  v_last4 text;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if p_kind not in ('points', 'pix') then
    raise exception 'forma invalida' using errcode = '22023';
  end if;
  select id into v_id from public.house_referrers where user_id = v_uid;
  if v_id is null then
    raise exception 'indicador nao encontrado' using errcode = 'P0002';
  end if;
  update public.house_referrers set payout_kind = p_kind where id = v_id;
  if p_kind = 'pix' then
    if not private.house_referral_pix_ok(p_pix_key)
      or pg_catalog.char_length(pg_catalog.btrim(coalesce(p_holder_name, ''))) < 2 then
      raise exception 'dados pix incompletos' using errcode = '22023';
    end if;
    v_digits := public.normalize_document(p_holder_document);
    if v_digits is null or v_digits = '' then
      v_hash := null;
      v_last4 := null;
    else
      v_hash := encode(
        extensions.digest(convert_to(v_digits, 'UTF8'), 'sha256'),
        'hex'
      );
      v_last4 := right(v_digits, 4);
    end if;
    insert into public.house_referrer_payout_details (
      referrer_id, pix_key, holder_name, holder_document_hash, holder_document_last4
    ) values (
      v_id, pg_catalog.btrim(p_pix_key), pg_catalog.btrim(p_holder_name), v_hash, v_last4
    )
    on conflict (referrer_id) do update
    set pix_key = excluded.pix_key,
        holder_name = excluded.holder_name,
        holder_document_hash = excluded.holder_document_hash,
        holder_document_last4 = excluded.holder_document_last4,
        updated_at = pg_catalog.now();
  end if;
end;
$$;

revoke all on function public.set_house_referrer_payout(text, text, text, text) from public;
grant execute on function public.set_house_referrer_payout(text, text, text, text)
  to authenticated;

-- A casa nova guarda o código. A confirmação é do Admin, junto da aprovação.
create or replace function public.note_player_house_referral(
  p_venue_id uuid,
  p_code text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_referrer uuid;
  v_code text := upper(pg_catalog.btrim(coalesce(p_code, '')));
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if v_code = '' then
    return;
  end if;
  if not exists (
    select 1 from public.venues venue
    where venue.id = p_venue_id and venue.owner_id = v_uid
  ) then
    raise exception 'not owner' using errcode = '42501';
  end if;
  select id into v_referrer
  from public.house_referrers
  where code = v_code;
  if v_referrer is null then
    raise exception 'codigo invalido' using errcode = 'P0002';
  end if;
  if exists (
    select 1 from public.house_referrers referrer
    where referrer.id = v_referrer and referrer.user_id = v_uid
  ) then
    raise exception 'autoindicacao' using errcode = 'P0001';
  end if;
  insert into public.house_referrals (referrer_id, venue_id, status)
  values (v_referrer, p_venue_id, 'pending')
  on conflict do nothing;
end;
$$;

revoke all on function public.note_player_house_referral(uuid, text) from public;
grant execute on function public.note_player_house_referral(uuid, text) to authenticated;

create or replace function private.confirm_house_referral(p_venue_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_referral public.house_referrals%rowtype;
  v_owner uuid;
  v_owner_email text;
  v_referrer_email text;
  v_referrer_user uuid;
  v_venue_doc text;
  v_venue_hash text;
begin
  if not private.is_admin_aal2() then
    raise exception 'not admin' using errcode = '42501';
  end if;
  if exists (
    select 1 from public.house_referrals
    where venue_id = p_venue_id and status = 'confirmed'
  ) then
    return;
  end if;
  select * into v_referral
  from public.house_referrals
  where venue_id = p_venue_id and status = 'pending'
  order by created_at
  limit 1
  for update;
  if not found then
    return;
  end if;
  select owner_id, document_digits into v_owner, v_venue_doc
  from public.venues where id = p_venue_id;
  select email into v_owner_email from auth.users where id = v_owner;
  select referrer.user_id, users.email
    into v_referrer_user, v_referrer_email
  from public.house_referrers referrer
  join auth.users users on users.id = referrer.user_id
  where referrer.id = v_referral.referrer_id;
  if v_venue_doc is not null and v_venue_doc <> '' then
    v_venue_hash := encode(
      extensions.digest(convert_to(v_venue_doc, 'UTF8'), 'sha256'),
      'hex'
    );
  end if;
  if v_owner = v_referrer_user or (
    v_owner_email is not null and v_referrer_email is not null
    and lower(v_owner_email) = lower(v_referrer_email)
  ) or (
    v_venue_doc is not null and v_venue_doc <> '' and exists (
      select 1 from public.venues other
      where other.owner_id = v_referrer_user
        and public.normalize_document(other.document_number) = v_venue_doc
    )
  ) or (
    v_venue_hash is not null and exists (
      select 1 from public.house_referrer_payout_details details
      where details.referrer_id = v_referral.referrer_id
        and details.holder_document_hash = v_venue_hash
    )
  ) then
    update public.house_referrals
    set status = 'rejected'
    where id = v_referral.id;
    return;
  end if;
  update public.house_referrals
  set status = 'confirmed',
      confirmed_at = pg_catalog.now(),
      confirmed_by = v_uid
  where id = v_referral.id;
  insert into public.house_referral_emails (referrer_id, kind, subject, body)
  select v_referral.referrer_id, 'joined',
    'A casa que você indicou entrou na EscapeMatch',
    'A casa foi aprovada. Quando houver reservas pagas e concluídas, a sua parte será calculada. Valores e prazos podem mudar.';
end;
$$;

revoke all on function private.confirm_house_referral(uuid)
  from public, anon, authenticated;

-- 5% da parte da EscapeMatch sobre o valor pago e concluído, no prazo padrão de 12 meses. Estorno gera desconto.
create or replace function public.accrue_house_referral(
  p_venue_id uuid,
  p_basis_cents integer,
  p_source_id text,
  p_reversal boolean default false
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_referral uuid;
  v_referrer uuid;
  v_rate integer;
  v_mode text;
  v_months integer;
  v_confirmed timestamptz;
  v_amount integer;
  v_kind text;
  v_payout text;
  v_point integer;
  v_points integer;
  v_user uuid;
  v_entry uuid;
  v_inserted integer;
begin
  if p_basis_cents is null or p_basis_cents <= 0 or coalesce(p_source_id, '') = '' then
    return;
  end if;
  select referral.id, referral.referrer_id, referral.confirmed_at
    into v_referral, v_referrer, v_confirmed
  from public.house_referrals referral
  where referral.venue_id = p_venue_id
    and referral.status = 'confirmed';
  if v_referral is null then
    return;
  end if;
  select rate_bps, term_mode, term_months
    into v_rate, v_mode, v_months
  from public.house_referral_settings
  where id = 1;
  if v_mode = 'months'
    and v_confirmed + make_interval(months => v_months) < pg_catalog.now() then
    return;
  end if;
  v_amount := (p_basis_cents * v_rate) / 10000;
  if v_amount <= 0 then
    return;
  end if;
  if p_reversal and not exists (
    select 1 from public.house_referral_commissions commission
    where commission.referral_id = v_referral
      and commission.source_id = p_source_id
      and commission.kind = 'accrual'
  ) then
    return;
  end if;
  v_kind := case when p_reversal then 'reversal' else 'accrual' end;
  select payout_kind, user_id into v_payout, v_user
  from public.house_referrers where id = v_referrer;
  insert into public.house_referral_commissions (
    referral_id, source_id, basis_cents, amount_cents, kind, payout_status
  ) values (
    v_referral, p_source_id, p_basis_cents, v_amount, v_kind,
    case
      when p_reversal then 'void'
      when v_payout = 'points' then 'points_credited'
      else 'open'
    end
  )
  on conflict do nothing;
  get diagnostics v_inserted = row_count;
  if v_inserted = 0 then
    return;
  end if;
  if p_reversal then
    update public.house_referral_commissions accrual
    set amount_cents = case
          when accrual.amount_cents - v_amount <= 0 then accrual.amount_cents
          else accrual.amount_cents - v_amount
        end,
        payout_status = case
          when accrual.amount_cents - v_amount <= 0 then 'void'
          else accrual.payout_status
        end
    where accrual.referral_id = v_referral
      and accrual.source_id = p_source_id
      and accrual.kind = 'accrual'
      and accrual.payout_status <> 'void';
  end if;
  if v_payout = 'points' then
    select point_value_cents into v_point
    from public.referral_program_settings
    where id = 1;
    v_point := coalesce(v_point, 1);
    if v_point < 1 then
      v_point := 1;
    end if;
    v_points := v_amount / v_point;
    if v_points > 0 and v_user is not null then
      if p_reversal then
        select id into v_entry
        from public.scape_point_entries
        where idempotency_key = 'house-referral:' || p_source_id || ':accrual';
        if v_entry is not null then
          insert into public.scape_point_entries (
            user_id, kind, points, amount_cents, relates_to, idempotency_key,
            client_key
          ) values (
            v_user, 'reversal', v_points, v_points * v_point, v_entry,
            'house-referral:' || p_source_id || ':reversal',
            'house-referral'
          )
          on conflict (idempotency_key) do nothing;
        end if;
      else
        insert into public.scape_point_entries (
          user_id, kind, points, amount_cents, idempotency_key, client_key,
          available_at
        ) values (
          v_user, 'accrual', v_points, v_points * v_point,
          'house-referral:' || p_source_id || ':accrual',
          'house-referral',
          pg_catalog.now()
        )
        on conflict (idempotency_key) do nothing
        returning id into v_entry;
        if v_entry is not null then
          insert into public.scape_point_entries (
            user_id, kind, points, amount_cents, relates_to, idempotency_key,
            client_key
          ) values (
            v_user, 'release', v_points, v_points * v_point, v_entry,
            'house-referral:' || p_source_id || ':release',
            'house-referral'
          )
          on conflict (idempotency_key) do nothing;
        end if;
      end if;
    end if;
  end if;
  insert into public.house_referral_emails (referrer_id, kind, subject, body)
  values (
    v_referrer,
    'commission',
    'Há uma atualização na indicação da casa',
    'Uma reserva paga e concluída alterou a sua parte. Reservas canceladas ou reembolsadas não entram. Se houver estorno depois, a parte é descontada. Valores e prazos podem mudar.'
  );
end;
$$;

revoke all on function public.accrue_house_referral(uuid, integer, text, boolean)
  from public, anon, authenticated;

create or replace function public.enqueue_house_referral_monthly()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_count integer;
begin
  insert into public.house_referral_emails (referrer_id, kind, subject, body)
  select referrer.id, 'monthly',
    'Resumo da sua indicação na EscapeMatch',
    'Este é o resumo do período. Valores e prazos podem mudar.'
  from public.house_referrers referrer
  where exists (
    select 1 from public.house_referrals referral
    where referral.referrer_id = referrer.id
      and referral.status = 'confirmed'
  );
  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

revoke all on function public.enqueue_house_referral_monthly()
  from public, anon, authenticated;

create or replace function public.admin_house_referral_payouts()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform private.admin_require();
  return coalesce((
    select pg_catalog.jsonb_agg(row_to_json(s) order by s.created_at)
    from (
      select
        commission.id,
        venue.name as venue_name,
        commission.amount_cents,
        commission.payout_status,
        commission.created_at
      from public.house_referral_commissions commission
      join public.house_referrals referral on referral.id = commission.referral_id
      join public.venues venue on venue.id = referral.venue_id
      join public.house_referrers referrer on referrer.id = referral.referrer_id
      where referrer.payout_kind = 'pix'
        and commission.kind = 'accrual'
        and commission.payout_status = 'open'
    ) s
  ), '[]'::jsonb);
end;
$$;

revoke all on function public.admin_house_referral_payouts() from public;
grant execute on function public.admin_house_referral_payouts() to authenticated;

create or replace function public.admin_approve_house_referral_payout(p_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.admin_require();
begin
  update public.house_referral_commissions
  set payout_status = 'approved_to_pay'
  where id = p_id
    and payout_status = 'open'
    and kind = 'accrual';
  if not found then
    raise exception 'pagamento nao encontrado' using errcode = 'P0002';
  end if;
  perform private.admin_audit(
    v_uid,
    'approve_house_referral_payout',
    'house_referral_commissions',
    p_id::text,
    pg_catalog.jsonb_build_object('payout_status', 'open'),
    pg_catalog.jsonb_build_object('payout_status', 'approved_to_pay')
  );
end;
$$;

revoke all on function public.admin_approve_house_referral_payout(uuid) from public;
grant execute on function public.admin_approve_house_referral_payout(uuid)
  to authenticated;

create or replace function public.admin_house_referral_settings()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_row public.house_referral_settings%rowtype;
begin
  perform private.admin_require();
  select * into v_row from public.house_referral_settings where id = 1;
  return pg_catalog.jsonb_build_object(
    'rate_bps', v_row.rate_bps,
    'source', v_row.source,
    'term_mode', v_row.term_mode,
    'term_months', v_row.term_months
  );
end;
$$;

revoke all on function public.admin_house_referral_settings() from public;
grant execute on function public.admin_house_referral_settings() to authenticated;

create or replace function public.admin_set_house_referral_settings(
  p_rate_bps integer,
  p_source text,
  p_term_mode text,
  p_term_months integer
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.admin_require();
  if p_source not in ('platform', 'venue')
    or p_term_mode not in ('months', 'while_active') then
    raise exception 'configuracao invalida' using errcode = '22023';
  end if;
  update public.house_referral_settings
  set rate_bps = p_rate_bps,
      source = p_source,
      term_mode = p_term_mode,
      term_months = p_term_months,
      updated_at = pg_catalog.now()
  where id = 1;
end;
$$;

revoke all on function public.admin_set_house_referral_settings(integer, text, text, integer)
  from public;
grant execute on function public.admin_set_house_referral_settings(integer, text, text, integer)
  to authenticated;

create or replace function private.house_referral_on_charge()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.status = 'refunded'
    and (tg_op = 'INSERT' or old.status is distinct from 'refunded') then
    perform public.accrue_house_referral(
      new.venue_id, new.amount_cents, new.id::text, true
    );
  elsif new.status = 'paid'
    and new.custody_released_at is not null
    and (
      tg_op = 'INSERT'
      or old.status is distinct from 'paid'
      or old.custody_released_at is null
    ) then
    perform public.accrue_house_referral(
      new.venue_id, new.amount_cents, new.id::text, false
    );
  end if;
  return new;
end;
$$;

revoke all on function private.house_referral_on_charge()
  from public, anon, authenticated;

drop trigger if exists payment_charges_house_referral on public.payment_charges;
create trigger payment_charges_house_referral
  after insert or update of status, custody_released_at
  on public.payment_charges
  for each row
  execute function private.house_referral_on_charge();

create or replace function private.house_referral_on_approval()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.status = 'approved'
    and old.status is distinct from 'approved'
    and private.is_admin_aal2() then
    perform private.confirm_house_referral(new.id);
  end if;
  return new;
end;
$$;

revoke all on function private.house_referral_on_approval()
  from public, anon, authenticated;

drop trigger if exists venues_confirm_house_referral on public.venues;
create trigger venues_confirm_house_referral
  after update of status on public.venues
  for each row
  execute function private.house_referral_on_approval();

do $cron$
begin
  if exists (
    select 1 from pg_catalog.pg_available_extensions where name = 'pg_cron'
  ) then
    create extension if not exists pg_cron;
    if exists (
      select 1 from cron.job where jobname = 'house-referral-monthly'
    ) then
      perform cron.unschedule('house-referral-monthly');
    end if;
    perform cron.schedule(
      'house-referral-monthly',
      '0 12 1 * *',
      'select public.enqueue_house_referral_monthly()'
    );
  else
    raise notice 'pg_cron ausente; resumo mensal da indicação não foi agendado';
  end if;
end
$cron$;
