-- Maioridade (18+) também no servidor.
--
-- Até aqui só o app barrava menor de 18 anos (GroupRules.isAdult). Quem
-- falasse direto com a API do Supabase criava conta e entrava em grupo com
-- qualquer nascimento, ou trocava o nascimento depois. Agora:
--
--  * cadastro com nascimento de menor de 18 anos é recusado em
--    private.handle_new_user;
--  * conta com nascimento de menor não entra em grupo nem cria grupo (a
--    cobrança não é tocada: sem grupo não há cobrança, e o insert em
--    payment_charges segue sem gatilho novo);
--  * a idade conta pela data de São Paulo, não pela do servidor;
--  * o nascimento, depois de definido, não muda pela conta do jogador
--    (corrigir erro fica com o suporte/admin). Definir quando está vazio
--    continua valendo.
--
-- Conta sem nascimento (anterior a esta regra, ou cadastro de casa parceira)
-- segue como estava: exigir o campo aqui quebraria as contas existentes.
-- Isso é decisão de produto e fica anotado no PR.

create or replace function private.is_adult(p_birth date)
returns boolean
language sql
stable
set search_path = ''
as $$
  select p_birth <= (
    (pg_catalog.now() at time zone 'America/Sao_Paulo')::date
    - interval '18 years'
  )::date;
$$;

revoke all on function private.is_adult(date)
  from public, anon, authenticated;

create or replace function private.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text;
  v_birth date;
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
  if v_birth is not null and not private.is_adult(v_birth) then
    raise exception 'menor de 18 anos' using errcode = '22023';
  end if;
  insert into public.profiles (id, display_name, birth_date)
  values (new.id, v_name, v_birth)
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
  select p.birth_date into v_birth from public.profiles p where p.id = v_user;
  if v_birth is not null and not private.is_adult(v_birth) then
    raise exception 'menor de 18 anos' using errcode = '42501';
  end if;
  return new;
end;
$$;

revoke all on function private.reject_minor_player()
  from public, anon, authenticated, service_role;

drop trigger if exists groups_reject_minor on public.groups;
create trigger groups_reject_minor
  before insert on public.groups
  for each row execute function private.reject_minor_player();

drop trigger if exists members_reject_minor on public.group_members;
create trigger members_reject_minor
  before insert on public.group_members
  for each row execute function private.reject_minor_player();

create or replace function private.profiles_birth_once()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.birth_date is distinct from old.birth_date
    and old.birth_date is not null
    and auth.uid() is not null
    -- A exclusão da conta (delete_my_account) zera o nascimento junto com
    -- deleted_at. O jogador não grava deleted_at: não há grant de coluna.
    and new.deleted_at is null
    and not private.is_admin()
  then
    raise exception 'nascimento ja definido' using errcode = '42501';
  end if;
  return new;
end;
$$;

revoke all on function private.profiles_birth_once()
  from public, anon, authenticated, service_role;

drop trigger if exists profiles_birth_once on public.profiles;
create trigger profiles_birth_once
  before update of birth_date on public.profiles
  for each row execute function private.profiles_birth_once();
