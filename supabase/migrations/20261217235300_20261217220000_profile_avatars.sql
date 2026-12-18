-- Foto de perfil do jogador.
--
-- O app mostrava retratos de banco de imagens para quem não tinha foto.
-- Isso era só no cliente. profiles não gravava avatar_url, então não há
-- URL falsa antiga para limpar. A coluna nasce nula: sem foto, o boneco.
--
-- Quem está num grupo lê a cópia em group_members.profile_avatar_url,
-- porque profiles_select só libera a própria linha.
--
-- Aplicar no remoto antes (ou junto) da versão do app que seleciona
-- profile_avatar_url. O cliente ainda abre o grupo se a coluna não existir.

alter table public.profiles
  add column if not exists avatar_url text;

alter table public.profiles
  drop constraint if exists profiles_avatar_url_shape;

alter table public.profiles
  add constraint profiles_avatar_url_shape check (
    avatar_url is null
    or avatar_url ~ '^https://eujlhicairvksvmssruz\.supabase\.co/storage/v1/object/public/avatars/[0-9a-f-]{36}/avatar\.jpg(\?v=[0-9]{1,16})?$'
  );

comment on column public.profiles.avatar_url is
  'URL pública no host do projeto, avatars/<uid>/avatar.jpg, com ?v= para o cache. Nula sem foto.';

alter table public.group_members
  add column if not exists profile_avatar_url text;

comment on column public.group_members.profile_avatar_url is
  'Cópia de profiles.avatar_url da conta sentada. Convidado fica nulo.';

create or replace function private.profiles_guard()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' and auth.uid() is not null then
    new.pagbank_customer_id := old.pagbank_customer_id;
    if not (
      exists (
        select 1
        from public.admins admin_row
        where admin_row.user_id = auth.uid()
      )
      and coalesce(auth.jwt() ->> 'aal', '') = 'aal2'
    ) then
      new.suspended_at := old.suspended_at;
    end if;
  end if;
  if tg_op = 'UPDATE' and new.avatar_url is distinct from old.avatar_url then
    if auth.uid() is distinct from old.id then
      new.avatar_url := old.avatar_url;
    elsif new.avatar_url is not null
      and new.avatar_url !~ (
        '^https://eujlhicairvksvmssruz\.supabase\.co/storage/v1/object/public/avatars/'
        || (select auth.uid())::text
        || '/avatar\.jpg(\?v=[0-9]{1,16})?$'
      )
    then
      raise exception 'invalid avatar' using errcode = '22023';
    end if;
  end if;
  return new;
end;
$$;

create or replace function private.sync_profile_avatar()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_table_name = 'profiles' then
    if tg_op = 'UPDATE' and new.avatar_url is not distinct from old.avatar_url then
      return new;
    end if;
    update public.group_members as member
      set profile_avatar_url = new.avatar_url
      where member.user_id = new.id;
    return new;
  end if;
  if tg_op = 'INSERT' and new.user_id is not null then
    select profile.avatar_url
      into new.profile_avatar_url
    from public.profiles as profile
    where profile.id = new.user_id;
  end if;
  return new;
end;
$$;

revoke all on function private.sync_profile_avatar()
  from public, anon, authenticated;

drop trigger if exists profiles_sync_avatar on public.profiles;
create trigger profiles_sync_avatar
  after insert or update of avatar_url on public.profiles
  for each row execute function private.sync_profile_avatar();

drop trigger if exists members_copy_avatar on public.group_members;
create trigger members_copy_avatar
  before insert on public.group_members
  for each row execute function private.sync_profile_avatar();

-- O Postgres do CI não traz storage.foldername/filename. No Supabase real
-- as funções oficiais ficam. O predicado da policy continua o mesmo:
-- a primeira pasta do objeto é o auth.uid().
do $stub$
begin
  if to_regprocedure('storage.foldername(text)') is null then
    execute $fn$
      create function storage.foldername(name text)
      returns text[]
      language sql
      immutable
      as $body$
        select case
          when name is null or position('/' in name) = 0 then '{}'::text[]
          else (
            select parts[1:array_length(parts, 1) - 1]
            from (select pg_catalog.string_to_array(name, '/') as parts) as parsed
          )
        end
      $body$
    $fn$;
    execute 'grant execute on function storage.foldername(text) to anon, authenticated, service_role';
  end if;
  if to_regprocedure('storage.filename(text)') is null then
    execute $fn$
      create function storage.filename(name text)
      returns text
      language sql
      immutable
      as $body$
        select case
          when name is null or name = '' then null
          else (
            pg_catalog.string_to_array(name, '/')
          )[pg_catalog.array_length(pg_catalog.string_to_array(name, '/'), 1)]
        end
      $body$
    $fn$;
    execute 'grant execute on function storage.filename(text) to anon, authenticated, service_role';
  end if;
end
$stub$;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'avatars',
  'avatars',
  true,
  5242880,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
set
  public = true,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

-- Bucket público: o arquivo abre pela URL conhecida, sem SELECT para anon.
-- SELECT amplo listaria o bucket e enumeraria o UUID de quem tem foto.
drop policy if exists avatars_public_read on storage.objects;

drop policy if exists avatars_owner_select on storage.objects;
create policy avatars_owner_select on storage.objects
  for select to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists avatars_owner_insert on storage.objects;
create policy avatars_owner_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and array_length(storage.foldername(name), 1) = 1
    and storage.filename(name) = 'avatar.jpg'
  );

drop policy if exists avatars_owner_update on storage.objects;
create policy avatars_owner_update on storage.objects
  for update to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  )
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and array_length(storage.foldername(name), 1) = 1
    and storage.filename(name) = 'avatar.jpg'
  );

drop policy if exists avatars_owner_delete on storage.objects;
create policy avatars_owner_delete on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop function if exists public.list_my_friends();

create function public.list_my_friends()
returns table (
  friendship_id uuid,
  user_id uuid,
  username text,
  display_name text,
  status text,
  incoming boolean,
  avatar_url text
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    f.id,
    case when f.requester_id = auth.uid() then f.addressee_id else f.requester_id end,
    p.username,
    p.display_name,
    f.status,
    f.addressee_id = auth.uid(),
    p.avatar_url
  from public.friendships f
  join public.profiles p
    on p.id = case
      when f.requester_id = auth.uid() then f.addressee_id
      else f.requester_id
    end
  where auth.uid() is not null
    and (f.requester_id = auth.uid() or f.addressee_id = auth.uid())
    and (f.status <> 'blocked' or f.blocked_by = auth.uid());
$$;

revoke all on function public.list_my_friends() from public, anon, authenticated;
grant execute on function public.list_my_friends() to authenticated, service_role;

drop function if exists public.list_my_crews();

create function public.list_my_crews()
returns table (
  crew_id uuid,
  crew_name text,
  photo_path text,
  created_by uuid,
  my_status text,
  member_id uuid,
  member_name text,
  member_username text,
  member_status text,
  member_avatar_url text
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    c.id,
    c.name,
    c.photo_path,
    c.created_by,
    mine.status,
    m.user_id,
    p.display_name,
    p.username,
    m.status,
    p.avatar_url
  from public.crews c
  join public.crew_members mine
    on mine.crew_id = c.id
   and mine.user_id = auth.uid()
   and mine.status in ('invited', 'accepted')
  join public.crew_members m
    on m.crew_id = c.id
   and m.status <> 'left'
  join public.profiles p on p.id = m.user_id
  where auth.uid() is not null
    and c.deleted_at is null;
$$;

revoke all on function public.list_my_crews() from public, anon, authenticated;
grant execute on function public.list_my_crews() to authenticated, service_role;

drop function if exists public.room_public_reviews(uuid, integer, integer);

create function public.room_public_reviews(
  p_room_id uuid,
  p_limit integer default 20,
  p_offset integer default 0
)
returns table (
  id uuid,
  first_name text,
  comment text,
  overall numeric,
  created_at timestamptz,
  reply text,
  reply_at timestamptz,
  total_count bigint
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if p_limit is null or p_limit < 1 or p_limit > 50
    or p_offset is null or p_offset < 0
  then
    raise exception 'página inválida' using errcode = '22023';
  end if;

  return query
  select
    review.id,
    pg_catalog.split_part(profile.display_name, ' ', 1),
    review.comment,
    review.overall,
    review.created_at,
    reply.body,
    reply.created_at,
    count(*) over ()
  from public.room_reviews review
  join public.profiles profile on profile.id = review.author_id
  join public.rooms room on room.id = review.room_id
  join public.venues venue on venue.id = room.venue_id
  left join public.review_replies reply on reply.review_id = review.id
  where private.reviews_enabled()
    and review.room_id = p_room_id
    and review.hidden_at is null
    and venue.status = 'approved'
    and venue.suspended_at is null
  order by review.created_at desc, review.id
  limit p_limit
  offset p_offset;
end;
$$;

comment on function public.room_public_reviews(uuid, integer, integer) is
  'Avaliação visível com o primeiro nome e a nota. Sem foto e sem o id de quem avaliou.';

revoke all on function public.room_public_reviews(uuid, integer, integer)
  from public, anon, authenticated, service_role;
grant execute on function public.room_public_reviews(uuid, integer, integer)
  to anon, authenticated;
