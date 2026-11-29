-- Só nos testes locais: fixture sem nascimento ganharia recusa em todo
-- insert de grupo. Preenche uma data adulta. Os testes da recusa zeram
-- o campo depois, de propósito. Não vai para produção.

create or replace function private.test_fill_adult_birth()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.birth_date is null then
    new.birth_date := date '1990-01-15';
  end if;
  return new;
end;
$$;

revoke all on function private.test_fill_adult_birth()
  from public, anon, authenticated, service_role;

drop trigger if exists profiles_test_fill_adult_birth on public.profiles;
create trigger profiles_test_fill_adult_birth
  before insert on public.profiles
  for each row execute function private.test_fill_adult_birth();

-- Perfis já existentes (semente das migrations).
update public.profiles
set birth_date = date '1990-01-15'
where birth_date is null;
