-- Foto de perfil com nome de objeto aleatório.
--
-- O bucket avatars é público e o objeto ficava em <uid>/avatar.jpg. Quem
-- soubesse o uuid de alguém (groups.created_by ainda é lido por anon)
-- montava a URL e abria a foto, inclusive a de menores, sem passar pela
-- máscara de group_members_public.
--
-- Fase 1 (esta migration):
-- * O objeto novo é <uid>/<32 hex aleatórios>.jpg, gerado no app com
--   Random.secure (128 bits). Sem listar o bucket (anon não tem SELECT em
--   storage.objects), a URL só chega a quem recebe profiles.avatar_url ou
--   group_members.profile_avatar_url, que já seguem a regra de vínculo.
-- * O formato antigo avatar.jpg continua aceito até o app 1.0.1 sair de
--   circulação, porque essa versão ainda sobe nesse nome.
-- * Contexto de servidor (service role, sem auth.uid()) pode gravar o
--   avatar_url no formato do próprio perfil, para o script
--   supabase/ops/avatars_nome_aleatorio.ts migrar as fotos atuais.
--
-- Fase 2 (outro PR, depois de subir app_min_versions e rodar o script):
-- tirar avatar.jpg da constraint, do guard e das policies.
--
-- Não aplicar em produção sem o ok do Nícolas.

alter table public.profiles
  drop constraint if exists profiles_avatar_url_shape;

alter table public.profiles
  add constraint profiles_avatar_url_shape check (
    avatar_url is null
    or avatar_url ~ '^https://eujlhicairvksvmssruz\.supabase\.co/storage/v1/object/public/avatars/[0-9a-f-]{36}/(avatar|[0-9a-f]{32})\.jpg(\?v=[0-9]{1,16})?$'
  );

comment on column public.profiles.avatar_url is
  'URL pública no host do projeto: avatars/<uid>/<32 hex aleatórios>.jpg (formato novo) ou avatars/<uid>/avatar.jpg (legado do app 1.0.1), com ?v= opcional. Nula sem foto.';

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
      || '/(avatar|[0-9a-f]{32})\.jpg(\?v=[0-9]{1,16})?$';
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
    and (
      storage.filename(name) = 'avatar.jpg'
      or storage.filename(name) ~ '^[0-9a-f]{32}\.jpg$'
    )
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
    and (
      storage.filename(name) = 'avatar.jpg'
      or storage.filename(name) ~ '^[0-9a-f]{32}\.jpg$'
    )
  );
