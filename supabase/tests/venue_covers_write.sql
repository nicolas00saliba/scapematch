-- Escrita da capa: só a pasta da própria casa, admin com aal2,
-- e as políticas conferem o caminho do arquivo.
-- supabase/migrations/20261228130000_venue_covers_write.sql

\set ON_ERROR_STOP on

do $$
declare
  v_expr text;
begin
  if to_regprocedure('private.venue_cover_write_allowed(text)') is null then
    raise exception 'private.venue_cover_write_allowed(text) não existe';
  end if;

  for v_expr in
    select coalesce(qual, '') || ' ' || coalesce(with_check, '')
    from pg_policies
    where schemaname = 'storage'
      and tablename = 'objects'
      and policyname in (
        'venue_covers_storage_insert',
        'venue_covers_storage_update',
        'venue_covers_storage_delete'
      )
  loop
    if v_expr !~ 'venue_cover_write_allowed\(name\)' then
      raise exception 'política de escrita da capa não usa o caminho do arquivo: %', v_expr;
    end if;
    if v_expr ~ 'split_part\(v\.name' then
      raise exception 'política de escrita da capa ainda compara o nome da casa: %', v_expr;
    end if;
  end loop;
end $$;

insert into auth.users (id, email, raw_user_meta_data)
values
  (
    'c0a11111-1111-4111-8111-111111111111',
    'dono-capa-a@example.com',
    '{"display_name":"Dono Capa A"}'
  ),
  (
    'c0b11111-1111-4111-8111-111111111111',
    'dono-capa-b@example.com',
    '{"display_name":"Dono Capa B"}'
  ),
  (
    'c0c11111-1111-4111-8111-111111111111',
    'admin-capa@example.com',
    '{"display_name":"Admin Capa"}'
  )
on conflict (id) do nothing;

insert into public.profiles (id, display_name)
values
  ('c0a11111-1111-4111-8111-111111111111', 'Dono Capa A'),
  ('c0b11111-1111-4111-8111-111111111111', 'Dono Capa B'),
  ('c0c11111-1111-4111-8111-111111111111', 'Admin Capa')
on conflict (id) do nothing;

insert into public.admins (user_id)
values ('c0c11111-1111-4111-8111-111111111111')
on conflict (user_id) do nothing;

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status, is_partner
) values
  (
    'c0a31111-1111-4111-8111-111111111111',
    'c0a11111-1111-4111-8111-111111111111',
    'curitiba', 'Casa Capa A', 'Centro', 'Rua Capa A', '31',
    '80010000', -25.43, -49.27, 4000, 'cnpj', '30303030000191', '4191999301',
    'approved', true
  ),
  (
    'c0b31111-1111-4111-8111-111111111111',
    'c0b11111-1111-4111-8111-111111111111',
    'curitiba', 'Casa Capa B', 'Centro', 'Rua Capa B', '32',
    '80010000', -25.43, -49.27, 4000, 'cnpj', '30303030000192', '4191999302',
    'approved', true
  )
on conflict (id) do nothing;

insert into storage.objects (bucket_id, name)
values
  ('venue-covers', 'c0b31111-1111-4111-8111-111111111111/cover.jpg');

-- Dono da casa A grava a própria capa.
select set_config('request.jwt.claim.sub', 'c0a11111-1111-4111-8111-111111111111', false);
select set_config('request.jwt.claim.aal', 'aal1', false);
set role authenticated;

do $$
begin
  insert into storage.objects (bucket_id, name)
  values ('venue-covers', 'c0a31111-1111-4111-8111-111111111111/cover.jpg');
end $$;

reset role;

-- Dono de A não grava, sobrescreve nem apaga a capa de B.
select set_config('request.jwt.claim.sub', 'c0a11111-1111-4111-8111-111111111111', false);
select set_config('request.jwt.claim.aal', 'aal1', false);
set role authenticated;

do $$
declare
  v_updated integer;
  v_deleted integer;
begin
  begin
    insert into storage.objects (bucket_id, name)
    values ('venue-covers', 'c0b31111-1111-4111-8111-111111111111/cover.jpg');
    raise exception 'dono de A gravou a capa de B';
  exception
    when insufficient_privilege then
      null;
    when others then
      if sqlerrm !~ 'row-level security|policy|new row violates' then
        raise exception 'insert indevido da capa de B: %', sqlerrm;
      end if;
  end;

  update storage.objects
  set name = name
  where bucket_id = 'venue-covers'
    and name = 'c0b31111-1111-4111-8111-111111111111/cover.jpg';
  get diagnostics v_updated = row_count;
  if v_updated <> 0 then
    raise exception 'dono de A sobrescreveu a capa de B';
  end if;

  delete from storage.objects
  where bucket_id = 'venue-covers'
    and name = 'c0b31111-1111-4111-8111-111111111111/cover.jpg';
  get diagnostics v_deleted = row_count;
  if v_deleted <> 0 then
    raise exception 'dono de A apagou a capa de B';
  end if;
end $$;

reset role;

-- Mesmo recorte depois de a casa A passar a se chamar pelo próprio id.
update public.venues
set name = id::text
where id = 'c0a31111-1111-4111-8111-111111111111';

select set_config('request.jwt.claim.sub', 'c0a11111-1111-4111-8111-111111111111', false);
select set_config('request.jwt.claim.aal', 'aal1', false);
set role authenticated;

do $$
declare
  v_updated integer;
  v_deleted integer;
  v_own integer;
begin
  select count(*) into v_own
  from storage.objects
  where bucket_id = 'venue-covers'
    and name = 'c0a31111-1111-4111-8111-111111111111/cover.jpg';
  if v_own <> 1 then
    raise exception 'dono de A perdeu a própria capa depois de renomear: %', v_own;
  end if;

  update storage.objects
  set name = name
  where bucket_id = 'venue-covers'
    and name = 'c0a31111-1111-4111-8111-111111111111/cover.jpg';
  get diagnostics v_updated = row_count;
  if v_updated <> 1 then
    raise exception 'dono de A não sobrescreveu a própria capa: %', v_updated;
  end if;

  begin
    insert into storage.objects (bucket_id, name)
    values ('venue-covers', 'c0b31111-1111-4111-8111-111111111111/cover.jpg');
    raise exception 'dono de A gravou a capa de B depois de renomear';
  exception
    when insufficient_privilege then
      null;
    when unique_violation then
      raise exception 'dono de A gravou a capa de B depois de renomear';
    when others then
      if sqlerrm !~ 'row-level security|policy|new row violates' then
        raise exception 'insert indevido da capa de B após rename: %', sqlerrm;
      end if;
  end;

  update storage.objects
  set name = name
  where bucket_id = 'venue-covers'
    and name = 'c0b31111-1111-4111-8111-111111111111/cover.jpg';
  get diagnostics v_updated = row_count;
  if v_updated <> 0 then
    raise exception 'dono de A sobrescreveu a capa de B depois de renomear';
  end if;

  delete from storage.objects
  where bucket_id = 'venue-covers'
    and name = 'c0b31111-1111-4111-8111-111111111111/cover.jpg';
  get diagnostics v_deleted = row_count;
  if v_deleted <> 0 then
    raise exception 'dono de A apagou a capa de B depois de renomear';
  end if;
end $$;

reset role;

-- Admin em aal1 não troca nem apaga a capa existente da casa A.
select set_config('request.jwt.claim.sub', 'c0c11111-1111-4111-8111-111111111111', false);
select set_config('request.jwt.claim.aal', 'aal1', false);
set role authenticated;

do $$
declare
  v_updated integer;
  v_deleted integer;
begin
  update storage.objects
  set name = name
  where bucket_id = 'venue-covers'
    and name = 'c0a31111-1111-4111-8111-111111111111/cover.jpg';
  get diagnostics v_updated = row_count;
  if v_updated <> 0 then
    raise exception 'admin aal1 sobrescreveu a capa de A';
  end if;

  delete from storage.objects
  where bucket_id = 'venue-covers'
    and name = 'c0a31111-1111-4111-8111-111111111111/cover.jpg';
  get diagnostics v_deleted = row_count;
  if v_deleted <> 0 then
    raise exception 'admin aal1 apagou a capa de A';
  end if;
end $$;

reset role;

do $$
declare
  v_intact integer;
begin
  select count(*) into v_intact
  from storage.objects
  where bucket_id = 'venue-covers'
    and name = 'c0a31111-1111-4111-8111-111111111111/cover.jpg';
  if v_intact <> 1 then
    raise exception 'capa de A não ficou intacta depois do admin aal1: %', v_intact;
  end if;
end $$;

-- Sem a capa de B, o INSERT do admin em aal1 nessa casa existente
-- precisa ser recusado pelo RLS.
delete from storage.objects
where bucket_id = 'venue-covers'
  and name = 'c0b31111-1111-4111-8111-111111111111/cover.jpg';

select set_config('request.jwt.claim.sub', 'c0c11111-1111-4111-8111-111111111111', false);
select set_config('request.jwt.claim.aal', 'aal1', false);
set role authenticated;

do $$
begin
  begin
    insert into storage.objects (bucket_id, name)
    values ('venue-covers', 'c0b31111-1111-4111-8111-111111111111/cover.jpg');
    raise exception 'admin aal1 gravou a capa de B';
  exception
    when insufficient_privilege then
      null;
    when others then
      if sqlerrm !~ 'row-level security|policy|new row violates' then
        raise exception 'insert de admin aal1 na casa B: %', sqlerrm;
      end if;
  end;
end $$;

reset role;

do $$
declare
  v_written integer;
begin
  select count(*) into v_written
  from storage.objects
  where bucket_id = 'venue-covers'
    and name = 'c0b31111-1111-4111-8111-111111111111/cover.jpg';
  if v_written <> 0 then
    raise exception 'admin aal1 deixou capa na casa B: %', v_written;
  end if;
end $$;

insert into storage.objects (bucket_id, name)
values
  ('venue-covers', 'c0b31111-1111-4111-8111-111111111111/cover.jpg');

-- Admin com aal2 grava, troca e apaga em qualquer casa.
select set_config('request.jwt.claim.sub', 'c0c11111-1111-4111-8111-111111111111', false);
select set_config('request.jwt.claim.aal', 'aal2', false);
set role authenticated;

do $$
declare
  v_updated integer;
  v_deleted integer;
begin
  update storage.objects
  set name = name
  where bucket_id = 'venue-covers'
    and name = 'c0a31111-1111-4111-8111-111111111111/cover.jpg';
  get diagnostics v_updated = row_count;
  if v_updated <> 1 then
    raise exception 'admin aal2 não sobrescreveu a capa de A: %', v_updated;
  end if;

  update storage.objects
  set name = name
  where bucket_id = 'venue-covers'
    and name = 'c0b31111-1111-4111-8111-111111111111/cover.jpg';
  get diagnostics v_updated = row_count;
  if v_updated <> 1 then
    raise exception 'admin aal2 não sobrescreveu a capa de B: %', v_updated;
  end if;

  delete from storage.objects
  where bucket_id = 'venue-covers'
    and name = 'c0b31111-1111-4111-8111-111111111111/cover.jpg';
  get diagnostics v_deleted = row_count;
  if v_deleted <> 1 then
    raise exception 'admin aal2 não apagou a capa de B: %', v_deleted;
  end if;

  insert into storage.objects (bucket_id, name)
  values ('venue-covers', 'c0b31111-1111-4111-8111-111111111111/cover.jpg');
end $$;

reset role;
