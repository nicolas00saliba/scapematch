-- Idade mínima 13 anos, com responsável legal de 13 a 17.
--
-- Decisão do dono em 29/12/2026, para as lojas. Abaixo de 13 continua
-- recusado. De 13 a 17 a conta grava só nome e contato do responsável e
-- a data da confirmação. A idade conta pela data de São Paulo.
--
-- Conta antiga sem nascimento segue igual: informa a data uma vez antes
-- de entrar ou criar grupo. Se essa data ficar entre 13 e 17, o
-- responsável entra no mesmo passo.
--
-- Não aplicar no projeto remoto neste PR.
-- Não renomear nem reaplicar 20261217180000_passport_enabled.sql.

alter table public.profiles
  add column if not exists guardian_name text,
  add column if not exists guardian_contact text,
  add column if not exists guardian_consent_at timestamptz;

alter table public.profiles
  drop constraint if exists profiles_guardian_name_ok,
  drop constraint if exists profiles_guardian_contact_ok;

alter table public.profiles
  add constraint profiles_guardian_name_ok check (
    guardian_name is null
    or char_length(trim(guardian_name)) between 2 and 80
  ),
  add constraint profiles_guardian_contact_ok check (
    guardian_contact is null
    or char_length(trim(guardian_contact)) between 5 and 120
  );

comment on column public.profiles.guardian_name is
  'Nome do responsável legal. Só de 13 a 17 anos. O grupo não lê.';
comment on column public.profiles.guardian_contact is
  'E-mail ou telefone do responsável. Só a própria conta lê.';
comment on column public.profiles.guardian_consent_at is
  'Quando a conta confirmou a autorização do responsável e a ciência dos pagamentos.';

grant select (guardian_name, guardian_contact, guardian_consent_at)
  on table public.profiles to authenticated;
grant update (guardian_name, guardian_contact, guardian_consent_at)
  on table public.profiles to authenticated;

-- Dado pessoal. Select de tabela anula revoke de coluna.
revoke select on table public.profiles from bot_readonly;
do $$
declare
  cols text;
begin
  select pg_catalog.string_agg(pg_catalog.quote_ident(column_name), ', ' order by ordinal_position)
    into cols
  from information_schema.columns
  where table_schema = 'public'
    and table_name = 'profiles'
    and column_name not in (
      'gender', 'escape_experience', 'play_language', 'play_style',
      'guardian_name', 'guardian_contact', 'guardian_consent_at'
    );
  execute format('grant select (%s) on table public.profiles to bot_readonly', cols);
end $$;

revoke select (guardian_name, guardian_contact, guardian_consent_at)
  on table public.profiles from bot_readonly;

create or replace function private.player_age(p_birth date)
returns integer
language sql
stable
set search_path = ''
as $$
  select private.age_on(
    p_birth,
    (pg_catalog.now() at time zone 'America/Sao_Paulo')::date
  );
$$;

create or replace function private.guardian_ready(
  p_name text,
  p_contact text,
  p_consent timestamptz
)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select
    p_consent is not null
    and char_length(trim(coalesce(p_name, ''))) between 2 and 80
    and char_length(trim(coalesce(p_contact, ''))) between 5 and 120;
$$;

revoke all on function private.player_age(date) from public, anon, authenticated, service_role;
revoke all on function private.guardian_ready(text, text, timestamptz)
  from public, anon, authenticated, service_role;

create or replace function private.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text;
  v_birth date;
  v_age integer;
  v_guardian_name text;
  v_guardian_contact text;
  v_consent timestamptz;
begin
  v_name := nullif(trim(new.raw_user_meta_data ->> 'display_name'), '');
  if v_name is null then
    v_name := split_part(coalesce(new.email, 'jogador'), '@', 1);
  end if;
  if char_length(v_name) > 80 then
    v_name := left(v_name, 80);
  end if;
  if char_length(v_name) < 1 then
    v_name := 'Jogador';
  end if;
  begin
    v_birth := nullif(new.raw_user_meta_data ->> 'birth_date', '')::date;
  exception
    when others then
      v_birth := null;
  end;
  v_guardian_name := nullif(trim(new.raw_user_meta_data ->> 'guardian_name'), '');
  v_guardian_contact := nullif(trim(new.raw_user_meta_data ->> 'guardian_contact'), '');
  if coalesce(new.raw_user_meta_data ->> 'guardian_consent', '') in ('true', 't', '1') then
    v_consent := pg_catalog.now();
  end if;
  if v_birth is not null then
    v_age := private.player_age(v_birth);
    if v_age is null or v_age < 13 then
      raise exception 'menor de 13 anos' using errcode = '22023';
    end if;
    if v_age < 18 and not private.guardian_ready(v_guardian_name, v_guardian_contact, v_consent) then
      raise exception 'responsavel_required' using errcode = '22023';
    end if;
    if v_age >= 18 then
      v_guardian_name := null;
      v_guardian_contact := null;
      v_consent := null;
    end if;
  end if;
  insert into public.profiles (
    id, display_name, birth_date, guardian_name, guardian_contact, guardian_consent_at
  )
  values (new.id, v_name, v_birth, v_guardian_name, v_guardian_contact, v_consent)
  on conflict (id) do nothing;
  return new;
end;
$$;

create or replace function private.reject_minor_player()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid;
  v_row jsonb := pg_catalog.to_jsonb(new);
  v_birth date;
  v_deleted timestamp with time zone;
  v_suspended timestamp with time zone;
  v_name text;
  v_contact text;
  v_consent timestamptz;
  v_age integer;
begin
  v_user := (
    v_row ->> case
      when tg_table_name = 'groups' then 'created_by'
      else 'user_id'
    end
  )::uuid;
  if v_user is null then
    return new;
  end if;
  select p.birth_date, p.deleted_at, p.suspended_at,
         p.guardian_name, p.guardian_contact, p.guardian_consent_at
    into v_birth, v_deleted, v_suspended, v_name, v_contact, v_consent
  from public.profiles p
  where p.id = v_user;
  if v_deleted is not null or v_suspended is not null then
    return new;
  end if;
  if v_birth is null then
    raise exception 'birth_date_required' using errcode = 'P0001';
  end if;
  v_age := private.player_age(v_birth);
  if v_age is null or v_age < 13 then
    raise exception 'menor de 13 anos' using errcode = '42501';
  end if;
  if v_age < 18 and not private.guardian_ready(v_name, v_contact, v_consent) then
    raise exception 'responsavel_required' using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists waitlist_reject_minor on public.waitlist;
create trigger waitlist_reject_minor
  before insert on public.waitlist
  for each row execute function private.reject_minor_player();

create or replace function private.profiles_age_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_age integer;
begin
  if new.deleted_at is not null then
    return new;
  end if;
  if new.birth_date is null then
    return new;
  end if;
  v_age := private.player_age(new.birth_date);
  if v_age is null or v_age < 13 then
    raise exception 'menor de 13 anos' using errcode = '22023';
  end if;
  if tg_op = 'UPDATE'
    and old.guardian_consent_at is not null
    and auth.uid() is not null
    and not private.is_admin()
    and (
      new.guardian_name is distinct from old.guardian_name
      or new.guardian_contact is distinct from old.guardian_contact
      or new.guardian_consent_at is distinct from old.guardian_consent_at
    )
  then
    raise exception 'responsavel ja definido' using errcode = '42501';
  end if;
  -- O jogador autenticado precisa do responsável. Carga de teste e suporte
  -- sem sessão podem gravar o nascimento; entrar e criar grupo continuam
  -- barrados pelo gatilho reject_minor_player.
  if v_age < 18 and auth.uid() is not null and not private.is_admin() then
    -- O primeiro consentimento vale a hora do servidor. O valor mandado
    -- pelo cliente é ignorado. Depois de gravado, a conta não troca.
    if tg_op = 'INSERT' then
      if private.guardian_ready(
        new.guardian_name,
        new.guardian_contact,
        pg_catalog.now()
      ) then
        new.guardian_consent_at := pg_catalog.now();
      end if;
    elsif old.guardian_consent_at is null
      and private.guardian_ready(
        new.guardian_name,
        new.guardian_contact,
        pg_catalog.now()
      )
    then
      new.guardian_consent_at := pg_catalog.now();
    end if;
    if not private.guardian_ready(
      new.guardian_name,
      new.guardian_contact,
      new.guardian_consent_at
    ) then
      raise exception 'responsavel_required' using errcode = '22023';
    end if;
  end if;
  return new;
end;
$$;

revoke all on function private.profiles_age_guard()
  from public, anon, authenticated, service_role;

drop trigger if exists profiles_age_guard on public.profiles;
create trigger profiles_age_guard
  before insert or update of birth_date, guardian_name, guardian_contact, guardian_consent_at
  on public.profiles
  for each row execute function private.profiles_age_guard();

alter table public.groups
  drop constraint if exists groups_entry_age_ok;

alter table public.groups
  add constraint groups_entry_age_ok check (
    (entry_min_age is null or entry_min_age between 13 and 99)
    and (entry_max_age is null or entry_max_age between 13 and 99)
    and (
      entry_min_age is null
      or entry_max_age is null
      or entry_min_age <= entry_max_age
    )
  );

comment on column public.groups.entry_min_age is
  'Idade mínima para entrar. Nulo: sem filtro de idade mínima. Nunca abaixo de 13.';


create or replace function private.profile_entry_block(
  p_group_id uuid,
  p_user uuid
)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_group public.groups%rowtype;
  v_birth date;
  v_gender text;
  v_experience text;
  v_language text;
  v_style text;
  v_age integer;
  v_today date := (pg_catalog.now() at time zone 'America/Sao_Paulo')::date;
  v_block text;
begin
  select * into v_group from public.groups where id = p_group_id;
  if not found or not private.group_has_entry_rules(v_group) then
    return null;
  end if;
  select birth_date, gender, escape_experience, play_language, play_style
    into v_birth, v_gender, v_experience, v_language, v_style
  from public.profiles
  where id = p_user;

  if v_group.entry_min_age is not null or v_group.entry_max_age is not null then
    if v_birth is null then
      return 'entry_age_required';
    end if;
    v_age := private.age_on(v_birth, v_today);
    if v_age is null or v_age < 13 then
      return 'menor de 13 anos';
    end if;
    if v_group.entry_min_age is not null and v_age < v_group.entry_min_age then
      return 'entry_age_mismatch';
    end if;
    if v_group.entry_max_age is not null and v_age > v_group.entry_max_age then
      return 'entry_age_mismatch';
    end if;
  end if;

  v_block := private.entry_list_blocks(
    v_group.entry_genders, v_gender, 'entry_gender_required', 'entry_gender_mismatch'
  );
  if v_block is not null then
    return v_block;
  end if;
  v_block := private.entry_list_blocks(
    v_group.entry_experiences, v_experience,
    'entry_experience_required', 'entry_experience_mismatch'
  );
  if v_block is not null then
    return v_block;
  end if;
  v_block := private.entry_list_blocks(
    v_group.entry_languages, v_language,
    'entry_language_required', 'entry_language_mismatch'
  );
  if v_block is not null then
    return v_block;
  end if;
  return private.entry_list_blocks(
    v_group.entry_play_styles, v_style, 'entry_style_required', 'entry_style_mismatch'
  );
end;
$$;

create or replace function private.guest_entry_block(
  p_group_id uuid,
  p_age integer,
  p_gender text,
  p_experience text,
  p_language text,
  p_style text
)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_group public.groups%rowtype;
  v_block text;
begin
  select * into v_group from public.groups where id = p_group_id;
  if not found or not private.group_has_entry_rules(v_group) then
    return null;
  end if;
  if v_group.entry_min_age is not null or v_group.entry_max_age is not null then
    if p_age is null then
      return 'entry_age_required';
    end if;
    if p_age < 13 then
      return 'menor de 13 anos';
    end if;
    if v_group.entry_min_age is not null and p_age < v_group.entry_min_age then
      return 'entry_age_mismatch';
    end if;
    if v_group.entry_max_age is not null and p_age > v_group.entry_max_age then
      return 'entry_age_mismatch';
    end if;
  end if;
  v_block := private.entry_list_blocks(
    v_group.entry_genders, p_gender, 'entry_gender_required', 'entry_gender_mismatch'
  );
  if v_block is not null then
    return v_block;
  end if;
  v_block := private.entry_list_blocks(
    v_group.entry_experiences, p_experience,
    'entry_experience_required', 'entry_experience_mismatch'
  );
  if v_block is not null then
    return v_block;
  end if;
  v_block := private.entry_list_blocks(
    v_group.entry_languages, p_language,
    'entry_language_required', 'entry_language_mismatch'
  );
  if v_block is not null then
    return v_block;
  end if;
  return private.entry_list_blocks(
    v_group.entry_play_styles, p_style, 'entry_style_required', 'entry_style_mismatch'
  );
end;
$$;


create or replace function public.set_group_entry_rules(
  p_group_id uuid,
  p_rules jsonb
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_group public.groups%rowtype;
  v_min integer;
  v_max integer;
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  select * into v_group from public.groups where id = p_group_id for update;
  if not found then
    raise exception 'group not found' using errcode = 'P0002';
  end if;
  if v_group.created_by is distinct from v_user then
    raise exception 'not creator' using errcode = '42501';
  end if;
  if v_group.cancelled_at is not null then
    raise exception 'group cancelled' using errcode = 'P0001';
  end if;

  if p_rules is null or p_rules = '{}'::jsonb then
    update public.groups
      set entry_min_age = null,
          entry_max_age = null,
          entry_genders = null,
          entry_experiences = null,
          entry_languages = null,
          entry_play_styles = null
      where id = p_group_id;
    return;
  end if;

  v_min := nullif(p_rules ->> 'min_age', '')::integer;
  v_max := nullif(p_rules ->> 'max_age', '')::integer;
  if v_min is not null and (v_min < 13 or v_min > 99) then
    raise exception 'entry_rules_invalid' using errcode = '22023';
  end if;
  if v_max is not null and (v_max < 13 or v_max > 99) then
    raise exception 'entry_rules_invalid' using errcode = '22023';
  end if;
  if v_min is not null and v_max is not null and v_min > v_max then
    raise exception 'entry_rules_invalid' using errcode = '22023';
  end if;

  update public.groups
    set entry_min_age = v_min,
        entry_max_age = v_max,
        entry_genders = private.normalized_entry_list(
          case when pg_catalog.jsonb_typeof(p_rules -> 'genders') = 'array'
            then array(select pg_catalog.jsonb_array_elements_text(p_rules -> 'genders'))
            else null end,
          array['woman', 'man', 'nonbinary', 'other']
        ),
        entry_experiences = private.normalized_entry_list(
          case when pg_catalog.jsonb_typeof(p_rules -> 'experiences') = 'array'
            then array(select pg_catalog.jsonb_array_elements_text(p_rules -> 'experiences'))
            else null end,
          array['first_time', 'played_few', 'experienced']
        ),
        entry_languages = private.normalized_entry_list(
          case when pg_catalog.jsonb_typeof(p_rules -> 'languages') = 'array'
            then array(select pg_catalog.jsonb_array_elements_text(p_rules -> 'languages'))
            else null end,
          array['pt', 'en', 'es', 'other']
        ),
        entry_play_styles = private.normalized_entry_list(
          case when pg_catalog.jsonb_typeof(p_rules -> 'play_styles') = 'array'
            then array(select pg_catalog.jsonb_array_elements_text(p_rules -> 'play_styles'))
            else null end,
          array['relaxed', 'focused', 'any']
        )
    where id = p_group_id;
end;
$$;


revoke all on function public.set_group_entry_rules(uuid, jsonb)
  from public, anon, authenticated;
grant execute on function public.set_group_entry_rules(uuid, jsonb)
  to authenticated, service_role;

create or replace function public.export_my_data()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_result jsonb;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  select pg_catalog.jsonb_build_object(
    'generated_at', pg_catalog.now(),
    'account', (
      select pg_catalog.jsonb_build_object(
        'id', p.id,
        'email', u.email,
        'display_name', p.display_name,
        'username', p.username,
        'birth_date', p.birth_date,
        'guardian_name', p.guardian_name,
        'guardian_contact', p.guardian_contact,
        'guardian_consent_at', p.guardian_consent_at,
        'gender', p.gender,
        'escape_experience', p.escape_experience,
        'play_language', p.play_language,
        'play_style', p.play_style,
        'cpf', p.cpf,
        'phone', p.phone,
        'created_at', p.created_at,
        'suspended_at', p.suspended_at,
        'deleted_at', p.deleted_at
      )
      from public.profiles p
      left join auth.users u on u.id = p.id
      where p.id = v_uid
    ),
    'sessions', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'group_id', m.group_id,
        'room', r.name,
        'venue', v.name,
        'starts_at', g.starts_at,
        'attendance', m.attendance,
        'payment_status', m.payment_status,
        'refund_status', m.refund_status,
        'joined_at', m.joined_at
      ) order by m.joined_at)
      from public.group_members m
      join public.groups g on g.id = m.group_id
      left join public.rooms r on r.id = g.room_id
      left join public.venues v on v.id = g.venue_id
      where m.user_id = v_uid
    ), '[]'::jsonb),
    'payments', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'id', c.id,
        'group_id', c.group_id,
        'amount_cents', c.amount_cents,
        'billing_type', c.billing_type,
        'status', c.status,
        'points_redeemed', c.points_redeemed,
        'created_at', c.created_at,
        'paid_at', c.paid_at,
        'refunded_at', c.refunded_at
      ) order by c.created_at)
      from public.payment_charges c
      where c.user_id = v_uid
    ), '[]'::jsonb),
    'points', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'kind', e.kind,
        'program', e.program,
        'points', e.points,
        'amount_cents', e.amount_cents,
        'created_at', e.created_at
      ) order by e.created_at)
      from public.scape_point_entries e
      where e.user_id = v_uid
    ), '[]'::jsonb),
    'saved_cards', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'brand', s.brand,
        'last4', s.last4,
        'created_at', s.created_at,
        'deactivated_at', s.deactivated_at
      ) order by s.created_at)
      from public.saved_cards s
      where s.user_id = v_uid
    ), '[]'::jsonb),
    'terms_accepted', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'audience', t.audience,
        'document', t.document_code,
        'version', t.document_version,
        'accepted_at', t.accepted_at
      ) order by t.accepted_at)
      from public.terms_acceptances t
      where t.user_id = v_uid
    ), '[]'::jsonb),
    'reviews', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'group_id', w.group_id,
        'overall', w.overall,
        'comment', w.comment,
        'created_at', w.created_at
      ) order by w.created_at)
      from public.room_reviews w
      where w.author_id = v_uid
    ), '[]'::jsonb),
    'friends', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'display_name', o.display_name,
        'username', o.username,
        'status', f.status,
        'direction', case when f.requester_id = v_uid then 'sent' else 'received' end,
        'since', f.created_at
      ) order by f.created_at)
      from public.friendships f
      join public.profiles o
        on o.id = case when f.requester_id = v_uid then f.addressee_id else f.requester_id end
      where (f.requester_id = v_uid or f.addressee_id = v_uid)
        and (f.status in ('pending', 'accepted') or f.blocked_by = v_uid)
    ), '[]'::jsonb),
    'absences', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'group_id', a.group_id,
        'venue', v.name,
        'marked_at', a.created_at
      ) order by a.created_at)
      from public.absences a
      left join public.venues v on v.id = a.venue_id
      where a.user_id = v_uid
    ), '[]'::jsonb),
    'checkins', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'group_id', k.group_id,
        'room', r.name,
        'venue', v.name,
        'marked_at', k.marked_at
      ) order by k.marked_at)
      from public.session_checkins k
      left join public.rooms r on r.id = k.room_id
      left join public.venues v on v.id = k.venue_id
      where k.user_id = v_uid
    ), '[]'::jsonb),
    'room_times', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'entry_id', e.id,
        'room', r.name,
        'group_name', e.group_name,
        'elapsed_seconds', e.elapsed_seconds,
        'escaped', e.escaped,
        'played_at', e.played_at,
        'label', m.label,
        'published', m.published
      ) order by e.played_at)
      from public.room_time_members m
      join public.room_time_entries e on e.id = m.entry_id
      left join public.rooms r on r.id = e.room_id
      where m.user_id = v_uid
    ), '[]'::jsonb),
    'waitlist', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'group_id', w.group_id,
        'display_name', w.display_name,
        'joined_at', w.joined_at,
        'offer_expires_at', w.offer_expires_at
      ) order by w.joined_at)
      from public.waitlist w
      where w.user_id = v_uid
    ), '[]'::jsonb),
    'review_reports', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'review_id', rr.review_id,
        'reason', rr.reason,
        'created_at', rr.created_at
      ) order by rr.created_at)
      from public.review_reports rr
      where rr.reporter_id = v_uid
    ), '[]'::jsonb),
    'crews', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'crew_id', c.id,
        'name', c.name,
        'my_status', cm.status,
        'created_by_me', c.created_by = v_uid,
        'joined_at', cm.created_at,
        'deleted_at', c.deleted_at
      ) order by cm.created_at)
      from public.crew_members cm
      join public.crews c on c.id = cm.crew_id
      where cm.user_id = v_uid
    ), '[]'::jsonb),
    'referral_codes', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'code', rc.code,
        'created_at', rc.created_at
      ) order by rc.created_at)
      from public.referral_codes rc
      where rc.owner_user_id = v_uid
    ), '[]'::jsonb),
    'referral_attributions', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'role', case when ra.subject_user_id = v_uid then 'indicado' else 'indicador' end,
        'code', ra.code,
        'status', ra.status,
        'starts_at', ra.starts_at,
        'ends_at', ra.ends_at,
        'created_at', ra.created_at
      ) order by ra.created_at)
      from public.referral_attributions ra
      where ra.subject_user_id = v_uid or ra.referrer_user_id = v_uid
    ), '[]'::jsonb),
    'passport_gifts', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'gift_id', g.gift_id,
        'code', g.code,
        'status', g.status,
        'delivered_at', g.delivered_at,
        'created_at', g.created_at
      ) order by g.created_at)
      from public.passport_gift_claims g
      where g.user_id = v_uid
    ), '[]'::jsonb),
    'notices', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'kind', n.kind,
        'title', n.title,
        'body', n.body,
        'group_id', n.group_id,
        'read_at', n.read_at,
        'created_at', n.created_at
      ) order by n.created_at)
      from public.app_notices n
      where n.user_id = v_uid
    ), '[]'::jsonb)
  ) into v_result;
  return v_result;
end;
$$;



create or replace function public.delete_my_account(p_confirm text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_blockers text[];
  v_deleted timestamptz;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if p_confirm is distinct from 'EXCLUIR' then
    raise exception 'confirmacao_invalida' using errcode = '22023';
  end if;

  select p.deleted_at into v_deleted
  from public.profiles p
  where p.id = v_uid
  for update;
  if not found then
    raise exception 'conta nao encontrada' using errcode = 'P0002';
  end if;
  if v_deleted is not null then
    return pg_catalog.jsonb_build_object('ok', true, 'user_id', v_uid);
  end if;

  v_blockers := private.account_deletion_blockers(v_uid);
  if pg_catalog.cardinality(v_blockers) > 0 then
    raise exception 'account_blocked: %', pg_catalog.array_to_string(v_blockers, ',')
      using errcode = 'P0001';
  end if;

  update public.profiles
  set display_name = 'Conta excluída',
      birth_date = null,
      guardian_name = null,
      guardian_contact = null,
      guardian_consent_at = null,
      gender = null,
      escape_experience = null,
      play_language = null,
      play_style = null,
      cpf = null,
      phone = null,
      username = null,
      device_install_id = null,
      show_in_room_ranking = false,
      deleted_at = pg_catalog.now()
  where id = v_uid;

  update public.group_members
  set display_name = 'Conta excluída'
  where user_id = v_uid;
  update public.waitlist
  set display_name = 'Conta excluída'
  where user_id = v_uid;
  update public.room_reviews
  set comment = ''
  where author_id = v_uid;
  -- Ranking de tempo: o nome sai e a linha deixa de ser pública.
  update public.room_time_members
  set label = 'Conta excluída',
      published = false
  where user_id = v_uid;
  update public.room_time_audit
  set before_state = private.scrub_time_members(before_state, v_uid),
      after_state = private.scrub_time_members(after_state, v_uid)
  where before_state::text like '%' || v_uid::text || '%'
     or after_state::text like '%' || v_uid::text || '%';

  delete from public.saved_cards where user_id = v_uid;
  delete from public.friendships
  where requester_id = v_uid or addressee_id = v_uid;
  delete from public.friend_invites where owner_id = v_uid;
  delete from public.crew_members where user_id = v_uid;
  delete from public.app_notices where user_id = v_uid;
  delete from public.venue_staff where user_id = v_uid;
  delete from public.profile_cpf_audit where user_id = v_uid;

  return pg_catalog.jsonb_build_object('ok', true, 'user_id', v_uid);
end;
$$;

revoke all on function public.export_my_data() from public, anon;
grant execute on function public.export_my_data() to authenticated;

revoke all on function public.delete_my_account(text) from public, anon;
grant execute on function public.delete_my_account(text) to authenticated;


