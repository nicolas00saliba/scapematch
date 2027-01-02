-- Nome de objeto aleatório no bucket avatars.
-- supabase/migrations/20270101160000_avatars_random_object_names.sql
-- Desfaz tudo no fim.

\set ON_ERROR_STOP on

begin;

insert into auth.users (id, email, raw_user_meta_data) values
  ('9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1', 'foto-aleatoria@example.com', '{"display_name":"Foto Aleatoria"}'),
  ('9f2b2b2b-b2b2-42b2-82b2-b2b2b2b2b2b2', 'foto-outra@example.com', '{"display_name":"Foto Outra"}');

-- Storage: o dono sobe <uid>/<32 hex>.jpg (dois nomes aleatórios; o legado avatar.jpg sai na fase 2).
select set_config('request.jwt.claim.sub', '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1', true);
set local role authenticated;

insert into storage.objects (bucket_id, name) values
  ('avatars', '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/0123456789abcdef0123456789abcdef.jpg'),
  ('avatars', '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/fedcba9876543210fedcba9876543210.jpg');

do $$
declare
  v_bad text;
begin
  foreach v_bad in array array[
    '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/foto.jpg',
    '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/0123456789ABCDEF0123456789ABCDEF.jpg',
    '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/123456789abcdef0123456789abcdef.jpg',
    '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/0123456789abcdef0123456789abcdef.png',
    '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/sub/0123456789abcdef0123456789abcdef.jpg',
    '9f2b2b2b-b2b2-42b2-82b2-b2b2b2b2b2b2/0123456789abcdef0123456789abcdef.jpg'
  ] loop
    begin
      insert into storage.objects (bucket_id, name) values ('avatars', v_bad);
      raise exception 'objeto fora do formato passou: %', v_bad;
    exception
      when insufficient_privilege then
        null;
    end;
  end loop;
end $$;

-- Perfil: o dono grava o formato novo e o legado, só na própria pasta.
update public.profiles
set avatar_url = 'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/0123456789abcdef0123456789abcdef.jpg'
where id = '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1';

update public.profiles
set avatar_url = 'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/fedcba9876543210fedcba9876543210.jpg?v=3'
where id = '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1';

do $$
declare
  v_bad text;
begin
  foreach v_bad in array array[
    'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9f2b2b2b-b2b2-42b2-82b2-b2b2b2b2b2b2/0123456789abcdef0123456789abcdef.jpg',
    'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/123456789abcdef0123456789abcdef.jpg',
    'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/0123456789ABCDEF0123456789ABCDEF.jpg',
    'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/foto.jpg',
    'https://evil.test/9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/0123456789abcdef0123456789abcdef.jpg'
  ] loop
    begin
      update public.profiles set avatar_url = v_bad where id = '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1';
      raise exception 'avatar_url fora do formato passou: %', v_bad;
    exception
      when sqlstate '22023' then
        null;
    end;
  end loop;
end $$;

-- Outra conta não troca a foto de ninguém (o guard devolve o valor antigo).
select set_config('request.jwt.claim.sub', '9f2b2b2b-b2b2-42b2-82b2-b2b2b2b2b2b2', true);
update public.profiles
set avatar_url = 'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/ffffffffffffffffffffffffffffffff.jpg'
where id = '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1';
reset role;

do $$
begin
  if (select avatar_url from public.profiles where id = '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1')
    is distinct from 'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/fedcba9876543210fedcba9876543210.jpg?v=3'
  then
    raise exception 'outra conta trocou a foto: %',
      (select avatar_url from public.profiles where id = '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1');
  end if;
end $$;

-- Servidor (sem auth.uid()): migra para o formato novo do próprio perfil.
select set_config('request.jwt.claim.sub', '', true);
update public.profiles
set avatar_url = 'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/0123456789abcdef0123456789abcdef.jpg'
where id = '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1';
-- Pasta de outra conta é ignorada.
update public.profiles
set avatar_url = 'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9f2b2b2b-b2b2-42b2-82b2-b2b2b2b2b2b2/0123456789abcdef0123456789abcdef.jpg'
where id = '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1';

do $$
begin
  if (select avatar_url from public.profiles where id = '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1')
    is distinct from 'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/0123456789abcdef0123456789abcdef.jpg'
  then
    raise exception 'servidor: %',
      (select avatar_url from public.profiles where id = '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1');
  end if;
end $$;

-- Exclusão da conta zera avatar_url e a cópia em group_members.
insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status
) values (
  '9f3c3c3c-c3c3-43c3-83c3-c3c3c3c3c3c3', '9f2b2b2b-b2b2-42b2-82b2-b2b2b2b2b2b2', 'curitiba', 'Casa Foto',
  'Centro', 'Rua das Flores', '32', '80010000', -25.43, -49.27, 5000,
  'cnpj', '91827364000103', '41988887403', 'approved'
);
insert into public.rooms (
  id, venue_id, name, theme, capacity, minimum_players, duration_minutes,
  difficulty, price_cents
) values (
  '9f4d4d4d-d4d4-44d4-84d4-d4d4d4d4d4d4', '9f3c3c3c-c3c3-43c3-83c3-c3c3c3c3c3c3',
  'Sala Foto', '', 6, 2, 60, 'medium', 8000
);
insert into public.groups (
  id, city_id, venue_id, room_id, starts_at, total_spots, minimum_spots,
  price_cents, created_by
) values (
  '9f5e5e5e-e5e5-45e5-85e5-e5e5e5e5e5e5', 'curitiba',
  '9f3c3c3c-c3c3-43c3-83c3-c3c3c3c3c3c3', '9f4d4d4d-d4d4-44d4-84d4-d4d4d4d4d4d4',
  '2026-10-01 18:00:00+00', 6, 2, 8000, '9f2b2b2b-b2b2-42b2-82b2-b2b2b2b2b2b2'
);
insert into public.group_members (
  group_id, user_id, display_name, is_creator, attendance, payment_status,
  refund_status, refund_reason, joined_at
) values (
  '9f5e5e5e-e5e5-45e5-85e5-e5e5e5e5e5e5', '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1', 'Foto Aleatoria', false,
  'joined', 'paid', 'none', 'none', '2026-09-01 12:00:00+00'
);

do $$
begin
  if (select profile_avatar_url from public.group_members
      where user_id = '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1') is distinct from 'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/0123456789abcdef0123456789abcdef.jpg'
  then
    raise exception 'fixture: cópia da foto não chegou ao grupo';
  end if;
end $$;

select set_config('request.jwt.claim.sub', '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1', true);
set local role authenticated;
select public.delete_my_account('EXCLUIR');
reset role;

do $$
begin
  if (select avatar_url from public.profiles where id = '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1') is not null then
    raise exception 'exclusão deixou avatar_url';
  end if;
  if (select profile_avatar_url from public.group_members where user_id = '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1') is not null then
    raise exception 'exclusão deixou a cópia da foto no grupo';
  end if;
  if (select deleted_at from public.profiles where id = '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1') is null then
    raise exception 'exclusão não marcou deleted_at';
  end if;
end $$;

-- Conta já excluída com foto antiga: a repetição tira a foto.
alter table public.profiles disable trigger user;
update public.profiles set avatar_url = 'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1/fedcba9876543210fedcba9876543210.jpg' where id = '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1';
alter table public.profiles enable trigger user;
set local role authenticated;
select public.delete_my_account('EXCLUIR');
reset role;
do $$
begin
  if (select avatar_url from public.profiles where id = '9f1a1a1a-a1a1-41a1-81a1-a1a1a1a1a1a1') is not null then
    raise exception 'repetição da exclusão deixou avatar_url';
  end if;
end $$;

rollback;
