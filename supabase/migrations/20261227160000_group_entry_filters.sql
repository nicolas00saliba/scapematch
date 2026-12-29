-- Filtros de entrada do grupo: idade, gênero e preferências que o perfil
-- pode informar. Sem filtro, o grupo continua aberto. Grupos antigos
-- nascem com as colunas nulas e seguem aceitando todo mundo.
--
-- A idade usa profiles.birth_date, que já existe e já é obrigatória para
-- entrar. Gênero e preferências são opcionais: só barram quando o grupo
-- pediu aquele critério e o perfil ainda não informou, ou informou outro.
-- A data de nascimento e esses campos não saem para outras contas.
--
-- A trava fica no insert de group_members e de waitlist, antes de qualquer
-- cobrança. create-charge só cobra quem já sentou.
--
-- Não aplicar no projeto remoto neste PR.

alter table public.profiles
  add column if not exists gender text,
  add column if not exists escape_experience text,
  add column if not exists play_language text,
  add column if not exists play_style text;

alter table public.profiles
  drop constraint if exists profiles_gender_ok,
  drop constraint if exists profiles_experience_ok,
  drop constraint if exists profiles_language_ok,
  drop constraint if exists profiles_play_style_ok;

alter table public.profiles
  add constraint profiles_gender_ok check (
    gender is null or gender in ('woman', 'man', 'nonbinary', 'other', 'prefer_not')
  ),
  add constraint profiles_experience_ok check (
    escape_experience is null
    or escape_experience in ('first_time', 'played_few', 'experienced')
  ),
  add constraint profiles_language_ok check (
    play_language is null or play_language in ('pt', 'en', 'es', 'other')
  ),
  add constraint profiles_play_style_ok check (
    play_style is null or play_style in ('relaxed', 'focused', 'any')
  );

comment on column public.profiles.gender is
  'Opcional. Só a própria conta lê. Não aparece no grupo.';
comment on column public.profiles.escape_experience is
  'Opcional. Experiência com escape room, só para filtro de entrada.';
comment on column public.profiles.play_language is
  'Opcional. Idioma preferido para jogar.';
comment on column public.profiles.play_style is
  'Opcional. Ritmo preferido do jogo.';

-- profiles já é select por coluna. Devolve só o que a própria conta edita.
grant select (gender, escape_experience, play_language, play_style)
  on table public.profiles to authenticated;
grant update (gender, escape_experience, play_language, play_style)
  on table public.profiles to authenticated;

-- Dado pessoal opcional. Select de tabela anula revoke de coluna, então
-- o bot_readonly perde o select da tabela e recebe de volta só as colunas
-- que já lia. As colunas novas ficam de fora.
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
    and column_name not in ('gender', 'escape_experience', 'play_language', 'play_style');
  execute format('grant select (%s) on table public.profiles to bot_readonly', cols);
end $$;

alter table public.groups
  add column if not exists entry_min_age integer,
  add column if not exists entry_max_age integer,
  add column if not exists entry_genders text[],
  add column if not exists entry_experiences text[],
  add column if not exists entry_languages text[],
  add column if not exists entry_play_styles text[];

alter table public.groups
  drop constraint if exists groups_entry_age_ok,
  drop constraint if exists groups_entry_genders_ok,
  drop constraint if exists groups_entry_experiences_ok,
  drop constraint if exists groups_entry_languages_ok,
  drop constraint if exists groups_entry_styles_ok;

alter table public.groups
  add constraint groups_entry_age_ok check (
    (entry_min_age is null or entry_min_age between 18 and 99)
    and (entry_max_age is null or entry_max_age between 18 and 99)
    and (
      entry_min_age is null
      or entry_max_age is null
      or entry_min_age <= entry_max_age
    )
  ),
  add constraint groups_entry_genders_ok check (
    entry_genders is null
    or entry_genders <@ array['woman', 'man', 'nonbinary', 'other']::text[]
  ),
  add constraint groups_entry_experiences_ok check (
    entry_experiences is null
    or entry_experiences <@ array['first_time', 'played_few', 'experienced']::text[]
  ),
  add constraint groups_entry_languages_ok check (
    entry_languages is null
    or entry_languages <@ array['pt', 'en', 'es', 'other']::text[]
  ),
  add constraint groups_entry_styles_ok check (
    entry_play_styles is null
    or entry_play_styles <@ array['relaxed', 'focused', 'any']::text[]
  );

comment on column public.groups.entry_min_age is
  'Idade mínima para entrar. Nulo: sem filtro de idade mínima. Nunca abaixo de 18.';
comment on column public.groups.entry_genders is
  'Gêneros aceitos. Nulo ou vazio: qualquer pessoa, inclusive quem não informou.';

-- A view lista colunas. Acrescentar no fim não muda a ordem antiga.
create or replace view public.groups_with_counts
with (security_invoker = true) as
select
  g.id,
  g.city_id,
  g.venue_id,
  g.room_id,
  g.session_id,
  g.starts_at,
  g.total_spots,
  g.minimum_spots,
  g.price_cents,
  g.price_mode,
  g.note,
  g.cancel_window_minutes,
  g.created_by,
  g.created_at,
  g.cancelled_at,
  g.cancel_reason,
  g.closed_at,
  g.closes_at,
  g.confirmed_at,
  (
    select count(*)::integer
    from public.group_members m
    where m.group_id = g.id
      and m.attendance <> 'cancelled'
      and m.payment_status in ('paid', 'reserved')
  ) as filled_spots,
  (
    select count(*)::integer
    from public.group_members m
    where m.group_id = g.id
      and m.attendance = 'confirmed'
  ) as confirmed_count,
  g.entry_min_age,
  g.entry_max_age,
  g.entry_genders,
  g.entry_experiences,
  g.entry_languages,
  g.entry_play_styles
from public.groups g;

grant select on public.groups_with_counts to anon, authenticated, service_role;

create or replace function private.age_on(p_birth date, p_on date)
returns integer
language sql
immutable
set search_path = ''
as $$
  select case
    when p_birth is null or p_on is null then null
    else pg_catalog.date_part('year', pg_catalog.age(p_on, p_birth))::integer
  end;
$$;

create or replace function private.group_has_entry_rules(p_group public.groups)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select
    p_group.entry_min_age is not null
    or p_group.entry_max_age is not null
    or coalesce(pg_catalog.cardinality(p_group.entry_genders), 0) > 0
    or coalesce(pg_catalog.cardinality(p_group.entry_experiences), 0) > 0
    or coalesce(pg_catalog.cardinality(p_group.entry_languages), 0) > 0
    or coalesce(pg_catalog.cardinality(p_group.entry_play_styles), 0) > 0;
$$;

create or replace function private.entry_list_blocks(
  p_allowed text[],
  p_value text,
  p_missing text,
  p_mismatch text
)
returns text
language plpgsql
immutable
set search_path = ''
as $$
begin
  if p_allowed is null or pg_catalog.cardinality(p_allowed) = 0 then
    return null;
  end if;
  if p_value is null or p_value = '' or p_value = 'prefer_not' then
    return p_missing;
  end if;
  if not (p_value = any (p_allowed)) then
    return p_mismatch;
  end if;
  return null;
end;
$$;

-- Devolve o código do bloqueio, ou nulo quando a pessoa pode entrar.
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
    if v_age is null or v_age < 18 then
      return 'menor de 18 anos';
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
    if p_age < 18 then
      return 'menor de 18 anos';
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

create or replace function private.reject_entry_filters()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_block text;
  v_group public.groups%rowtype;
begin
  if tg_table_name = 'group_members' and new.user_id is null then
    select * into v_group from public.groups where id = new.group_id;
    if found and private.group_has_entry_rules(v_group)
       and coalesce(pg_catalog.current_setting('escapematch.guest_entry', true), '') <> 'ok'
    then
      raise exception 'entry_guest_required' using errcode = 'P0001';
    end if;
    return new;
  end if;
  if new.user_id is null then
    return new;
  end if;
  v_block := private.profile_entry_block(new.group_id, new.user_id);
  if v_block is not null then
    raise exception '%', v_block using errcode = 'P0001';
  end if;
  return new;
end;
$$;

drop trigger if exists members_reject_entry_filters on public.group_members;
create trigger members_reject_entry_filters
  before insert on public.group_members
  for each row execute function private.reject_entry_filters();

drop trigger if exists waitlist_reject_entry_filters on public.waitlist;
create trigger waitlist_reject_entry_filters
  before insert on public.waitlist
  for each row execute function private.reject_entry_filters();

revoke all on function private.age_on(date, date) from public, anon, authenticated;
revoke all on function private.group_has_entry_rules(public.groups) from public, anon, authenticated;
revoke all on function private.entry_list_blocks(text[], text, text, text) from public, anon, authenticated;
revoke all on function private.profile_entry_block(uuid, uuid) from public, anon, authenticated;
revoke all on function private.guest_entry_block(uuid, integer, text, text, text, text) from public, anon, authenticated;
revoke all on function private.reject_entry_filters() from public, anon, authenticated;

create or replace function private.normalized_entry_list(p_values text[], p_allowed text[])
returns text[]
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_item text;
  v_out text[] := '{}';
begin
  if p_values is null then
    return null;
  end if;
  foreach v_item in array p_values loop
    if v_item is null or v_item = '' then
      continue;
    end if;
    if not (v_item = any (p_allowed)) then
      raise exception 'entry_rules_invalid' using errcode = '22023';
    end if;
    if not (v_item = any (v_out)) then
      v_out := v_out || v_item;
    end if;
  end loop;
  if pg_catalog.cardinality(v_out) = 0 then
    return null;
  end if;
  return v_out;
end;
$$;

revoke all on function private.normalized_entry_list(text[], text[])
  from public, anon, authenticated;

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
  if v_min is not null and (v_min < 18 or v_min > 99) then
    raise exception 'entry_rules_invalid' using errcode = '22023';
  end if;
  if v_max is not null and (v_max < 18 or v_max > 99) then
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

-- Quem já sentou continua. A regra nova vale só para quem ainda vai entrar.
-- Na criação, o organizador precisa caber na regra que acabou de gravar.
create or replace function private.assert_seated_match_entry(p_group_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_member record;
  v_block text;
begin
  for v_member in
    select user_id
    from public.group_members
    where group_id = p_group_id
      and attendance <> 'cancelled'
      and user_id is not null
  loop
    v_block := private.profile_entry_block(p_group_id, v_member.user_id);
    if v_block is not null then
      raise exception '%', v_block using errcode = 'P0001';
    end if;
  end loop;
end;
$$;

revoke all on function private.assert_seated_match_entry(uuid)
  from public, anon, authenticated;

create or replace function public.create_group(
  p_session_id uuid,
  p_total_spots integer,
  p_note text,
  p_minimum_spots integer,
  p_entry_rules jsonb
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  v_id := public.create_group(p_session_id, p_total_spots, p_note, p_minimum_spots);
  if p_entry_rules is not null and p_entry_rules <> '{}'::jsonb then
    perform public.set_group_entry_rules(v_id, p_entry_rules);
    perform private.assert_seated_match_entry(v_id);
  end if;
  return v_id;
end;
$$;

create or replace function public.create_group_with_party(
  p_session_id uuid,
  p_open_spots integer,
  p_note text,
  p_companion_ids uuid[],
  p_minimum_spots integer,
  p_entry_rules jsonb
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  v_id := public.create_group_with_party(
    p_session_id, p_open_spots, p_note, p_companion_ids, p_minimum_spots
  );
  if p_entry_rules is not null and p_entry_rules <> '{}'::jsonb then
    perform public.set_group_entry_rules(v_id, p_entry_rules);
    perform private.assert_seated_match_entry(v_id);
  end if;
  return v_id;
end;
$$;

revoke all on function public.create_group(uuid, integer, text, integer, jsonb)
  from public, anon, authenticated;
revoke all on function public.create_group_with_party(uuid, integer, text, uuid[], integer, jsonb)
  from public, anon, authenticated;
grant execute on function public.create_group(uuid, integer, text, integer, jsonb)
  to authenticated, service_role;
grant execute on function public.create_group_with_party(uuid, integer, text, uuid[], integer, jsonb)
  to authenticated, service_role;

-- Convidado não tem perfil. Quem adiciona informa só o que o grupo pediu.
-- Esses dados não ficam gravados na cadeira.
drop function if exists public.add_group_guest(uuid, text, text);

create or replace function public.add_group_guest(
  p_group_id uuid,
  p_name text,
  p_avatar_path text,
  p_guest_age integer default null,
  p_guest_gender text default null,
  p_guest_experience text default null,
  p_guest_language text default null,
  p_guest_play_style text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_group public.groups%rowtype;
  v_room public.rooms%rowtype;
  v_name text;
  v_path text;
  v_holding integer;
  v_offer integer;
  v_member_id uuid;
  v_block text;
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;

  select *
    into v_group
  from public.groups
  where id = p_group_id
  for update;
  if not found then
    raise exception 'group not found' using errcode = 'P0002';
  end if;
  if v_group.cancelled_at is not null then
    raise exception 'group cancelled' using errcode = 'P0001';
  end if;
  if v_group.starts_at <= pg_catalog.now() then
    raise exception 'session started' using errcode = 'P0001';
  end if;
  if v_group.confirmed_at is null
    and v_group.closes_at is not null
    and v_group.closes_at <= pg_catalog.now()
  then
    raise exception 'O prazo deste grupo acabou' using errcode = 'P0001';
  end if;
  if v_group.closed_at is not null then
    raise exception 'group full' using errcode = 'P0001';
  end if;

  select * into v_room from public.rooms where id = v_group.room_id;
  if v_group.starts_at + make_interval(mins => v_room.duration_minutes) <= pg_catalog.now() then
    raise exception 'session ended' using errcode = 'P0001';
  end if;

  if not exists (
    select 1
    from public.group_members host
    where host.group_id = p_group_id
      and host.user_id = v_user
      and host.attendance <> 'cancelled'
  ) then
    raise exception 'not member' using errcode = '42501';
  end if;

  v_name := pg_catalog.btrim(pg_catalog.regexp_replace(coalesce(p_name, ''), '\s+', ' ', 'g'));
  if v_name is null
    or pg_catalog.char_length(v_name) < 1
    or pg_catalog.char_length(v_name) > 80
    or v_name ~ '[[:cntrl:]]'
  then
    raise exception 'invalid name' using errcode = '22023';
  end if;

  v_path := nullif(pg_catalog.btrim(coalesce(p_avatar_path, '')), '');
  if v_path is not null and (
    not private.guest_avatar_name_ok(v_path)
    or pg_catalog.split_part(v_path, '/', 2) is distinct from p_group_id::text
  ) then
    raise exception 'invalid avatar' using errcode = '22023';
  end if;

  select count(*)::integer
    into v_holding
  from public.group_members member
  where member.group_id = p_group_id
    and member.attendance <> 'cancelled'
    and (
      member.payment_status in ('paid', 'reserved')
      or member.user_id is null
    );

  select count(*)::integer
    into v_offer
  from public.waitlist
  where group_id = p_group_id
    and offer_expires_at is not null
    and offer_expires_at > pg_catalog.now();

  if v_holding + v_offer >= v_group.total_spots then
    raise exception 'group full' using errcode = 'P0001';
  end if;

  v_block := private.guest_entry_block(
    p_group_id,
    p_guest_age,
    p_guest_gender,
    p_guest_experience,
    p_guest_language,
    p_guest_play_style
  );
  if v_block is not null then
    raise exception '%', v_block using errcode = 'P0001';
  end if;

  perform pg_catalog.set_config('escapematch.guest_entry', 'ok', true);

  insert into public.group_members (
    group_id, user_id, display_name, is_creator, payment_status, invited_by, avatar_path
  ) values (
    p_group_id, null, v_name, false, 'pending', v_user, v_path
  )
  returning id into v_member_id;

  return v_member_id;
end;
$$;

revoke all on function public.add_group_guest(uuid, text, text, integer, text, text, text, text)
  from public, anon;
grant execute on function public.add_group_guest(uuid, text, text, integer, text, text, text, text)
  to authenticated, service_role;

-- Exportação e exclusão passam a incluir e apagar os campos opcionais.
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


comment on function public.export_my_data() is
  'Exporta os dados da própria conta (LGPD, acesso e portabilidade).';

revoke all on function public.export_my_data() from public, anon;
grant execute on function public.export_my_data() to authenticated;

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


comment on function public.delete_my_account(text) is
  'Anonimiza a própria conta e apaga os dados só pessoais. Guarda o registro financeiro sem nome nem documento. O login sai pela função de borda delete-account.';

revoke all on function public.delete_my_account(text) from public, anon;
grant execute on function public.delete_my_account(text) to authenticated;

-- A assinatura de oito argumentos tem default nos cinco últimos.
-- Cliente antigo que manda só grupo, nome e avatar continua chamando.
