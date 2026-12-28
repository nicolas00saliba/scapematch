-- A escrita da capa da casa passa a conferir o caminho do arquivo,
-- no mesmo formato da leitura (`venue_cover_object_allowed`).
-- Só o dono da casa, ou um admin com aal2, grava, troca ou apaga
-- `venue-covers/<id>/cover.jpg`.
--
-- Não aplicar no remoto sem o Nícolas.

create or replace function private.venue_cover_write_allowed(object_name text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select object_name = pg_catalog.split_part(object_name, '/', 1) || '/cover.jpg'
    and exists (
      select 1
      from public.venues v
      where v.id::text = pg_catalog.split_part(object_name, '/', 1)
        and (
          v.owner_id = (select auth.uid())
          or private.is_admin_aal2()
        )
    );
$$;

revoke all on function private.venue_cover_write_allowed(text)
  from public, anon, authenticated;
do $$
begin
  if exists (select 1 from pg_roles where rolname = 'bot_readonly') then
    revoke all on function private.venue_cover_write_allowed(text)
      from bot_readonly;
  end if;
end $$;
grant execute on function private.venue_cover_write_allowed(text)
  to authenticated, service_role;

drop policy if exists venue_covers_storage_insert on storage.objects;
create policy venue_covers_storage_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'venue-covers'
    and private.venue_cover_write_allowed(name)
  );

drop policy if exists venue_covers_storage_update on storage.objects;
create policy venue_covers_storage_update on storage.objects
  for update to authenticated
  using (
    bucket_id = 'venue-covers'
    and private.venue_cover_write_allowed(name)
  )
  with check (
    bucket_id = 'venue-covers'
    and private.venue_cover_write_allowed(name)
  );

drop policy if exists venue_covers_storage_delete on storage.objects;
create policy venue_covers_storage_delete on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'venue-covers'
    and private.venue_cover_write_allowed(name)
  );
