-- Data de nascimento obrigatória para entrar ou criar grupo.
--
-- Até aqui private.reject_minor_player só barrava quem já tinha
-- nascimento de menor de 18 anos. Conta sem data passava. Agora o
-- mesmo gatilho (groups_reject_minor e members_reject_minor) recusa
-- birth_date nulo com o erro birth_date_required. A idade continua
-- contando pela data de São Paulo. Não exige o campo no cadastro
-- isolado: quem ainda não informou completa a data no app, uma vez
-- (profiles_birth_once), antes de entrar ou criar o grupo.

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
  select p.birth_date, p.deleted_at, p.suspended_at
    into v_birth, v_deleted, v_suspended
  from public.profiles p
  where p.id = v_user;
  -- Conta excluída ou suspensa: o gatilho reject_suspended responde.
  -- Sem isto, o nascimento zerado na exclusão viraria birth_date_required.
  if v_deleted is not null or v_suspended is not null then
    return new;
  end if;
  if v_birth is null then
    raise exception 'birth_date_required' using errcode = 'P0001';
  end if;
  if not private.is_adult(v_birth) then
    raise exception 'menor de 18 anos' using errcode = '42501';
  end if;
  return new;
end;
$$;
