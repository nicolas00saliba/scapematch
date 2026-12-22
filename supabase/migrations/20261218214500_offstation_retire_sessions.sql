-- Sem a Offstation ativa, o horário integrated que ela abriu não fica
-- vendável. Não aplicado no remoto.
--
-- Desligar a conexão, pausar (enabled falso) ou trocar o provedor
-- cancela a sessão futura integrated que não tem grupo. Horário
-- manual e sessão com reserva ficam. O gatilho cobre a função, a
-- Edge Function e um update direto: a tela não precisa lembrar.

create or replace function private.retire_offstation_sessions(p_room_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.calendar_lock_room(p_room_id);
  update public.room_sessions session
    set cancelled_at = pg_catalog.now()
  where session.room_id = p_room_id
    and session.availability = 'integrated'
    and session.cancelled_at is null
    and session.starts_at > pg_catalog.now()
    and not exists (
      select 1
      from public.groups grp
      where grp.cancelled_at is null
        and (
          grp.session_id = session.id
          or (
            grp.room_id = session.room_id
            and grp.starts_at = session.starts_at
          )
        )
    );
end;
$$;

comment on function private.retire_offstation_sessions(uuid) is
  'Tira da vitrine o horário futuro que a Offstation abriu e ninguém reservou.';

revoke all on function private.retire_offstation_sessions(uuid)
  from public, anon, authenticated, service_role;

create or replace function private.calendar_retire_on_offstation_stop()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    if old.provider = 'offstation_adrena' then
      perform private.retire_offstation_sessions(old.room_id);
    end if;
    return old;
  end if;
  if old.provider = 'offstation_adrena'
    and (
      new.provider is distinct from 'offstation_adrena'
      or (old.enabled and new.enabled is not true)
    )
  then
    perform private.retire_offstation_sessions(old.room_id);
  end if;
  return new;
end;
$$;

comment on function private.calendar_retire_on_offstation_stop() is
  'Dispara ao apagar a conexão, pausar ou sair da Offstation.';

revoke all on function private.calendar_retire_on_offstation_stop()
  from public, anon, authenticated, service_role;

drop trigger if exists calendar_retire_integrated on public.calendar_connections;
create trigger calendar_retire_integrated
  after update of provider, enabled or delete
  on public.calendar_connections
  for each row
  execute function private.calendar_retire_on_offstation_stop();
