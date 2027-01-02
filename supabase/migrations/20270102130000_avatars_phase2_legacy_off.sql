-- Passo d da fase 2 do bucket avatars: versão mínima 1.0.2 e fim do
-- formato avatar.jpg.
--
-- NÃO MESCLAR nem aplicar antes de: (1) a Edge Function delete-account da
-- main publicada; (2) a 20270102120000 aplicada; (3) o app 1.0.2 (build 6)
-- publicado nas duas lojas e a maioria dos usuários atualizada; (4) o script
-- supabase/ops/avatars_nome_aleatorio.ts rodado com --apply. No passo d:
-- mesclar este PR, rodar --so-varrer de novo (o 1.0.0/1.0.1 ainda pode gravar
-- avatar.jpg), conferir que nenhum perfil usa avatar.jpg e aplicar com
-- supabase db push, em transação, registrando 20270102130000. Cada passo com
-- o ok do Nícolas. As migrations chegam ao remoto à mão; nenhum workflow
-- aplica no merge.
--
-- 1. app_min_versions: Android e iOS exigem 1.0.2 (o 1.0.0/1.0.1 ainda
--    gravam <uid>/avatar.jpg); o iOS ganha o link da App Store.
-- 2. avatar.jpg sai da constraint profiles_avatar_url_shape, do guard
--    private.profiles_guard e das policies de INSERT/UPDATE do bucket.
--    Só <uid>/<32 hex>.jpg.

-- 1. Versão mínima.
update public.app_min_versions
set min_version = '1.0.2',
    updated_at = pg_catalog.now()
where platform in ('android', 'ios');

update public.app_min_versions
set store_url = 'https://apps.apple.com/br/app/escapematch/id6853685000'
where platform = 'ios'
  and store_url is null;

-- 2. Só o nome aleatório.
alter table public.profiles
  drop constraint if exists profiles_avatar_url_shape;

alter table public.profiles
  add constraint profiles_avatar_url_shape check (
    avatar_url is null
    or avatar_url ~ '^https://eujlhicairvksvmssruz\.supabase\.co/storage/v1/object/public/avatars/[0-9a-f-]{36}/[0-9a-f]{32}\.jpg(\?v=[0-9]{1,16})?$'
  );

comment on column public.profiles.avatar_url is
  'URL pública no host do projeto: avatars/<uid>/<32 hex aleatórios>.jpg, com ?v= opcional. Nula sem foto.';

create or replace function private.profiles_guard()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_shape text;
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
    v_shape := '^https://eujlhicairvksvmssruz\.supabase\.co/storage/v1/object/public/avatars/'
      || old.id::text
      || '/[0-9a-f]{32}\.jpg(\?v=[0-9]{1,16})?$';
    if auth.uid() is null then
      -- Servidor (service role ou migração): só o formato do próprio perfil.
      if new.avatar_url is not null and new.avatar_url !~ v_shape then
        new.avatar_url := old.avatar_url;
      end if;
    elsif auth.uid() is distinct from old.id then
      new.avatar_url := old.avatar_url;
    elsif new.avatar_url is not null and new.avatar_url !~ v_shape then
      raise exception 'invalid avatar' using errcode = '22023';
    end if;
  end if;
  return new;
end;
$$;

drop policy if exists avatars_owner_insert on storage.objects;
create policy avatars_owner_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and array_length(storage.foldername(name), 1) = 1
    and storage.filename(name) ~ '^[0-9a-f]{32}\.jpg$'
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
    and storage.filename(name) ~ '^[0-9a-f]{32}\.jpg$'
  );
