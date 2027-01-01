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
-- varrer o bucket inteiro (--so-varrer lista toda pasta com */avatar.jpg,
-- inclusive de conta sem avatar_url ou excluída), tratar o que sobrou e
-- só então tirar avatar.jpg da constraint, do guard e das policies.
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

-- Exclusão da conta tira a foto. delete_my_account (igual à do
-- 20261229120000) agora zera avatar_url; o trigger profiles_sync_avatar
-- copia o nulo para group_members.profile_avatar_url. O arquivo no bucket
-- sai na Edge Function delete-account (removeAvatars), com a service role,
-- antes de tirar o login.
create or replace function public.delete_my_account(p_confirm text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_blockers text[];
  v_deleted timestamptz;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if p_confirm is distinct from 'EXCLUIR' then
    raise exception 'confirmacao_invalida' using errcode = '22023';
  end if;

  select p.deleted_at into v_deleted
  from public.profiles p
  where p.id = v_uid
  for update;
  if not found then
    raise exception 'conta nao encontrada' using errcode = 'P0002';
  end if;
  if v_deleted is not null then
    -- Conta excluída antes desta versão: a foto também sai na repetição.
    update public.profiles
    set avatar_url = null
    where id = v_uid
      and avatar_url is not null;
    return pg_catalog.jsonb_build_object('ok', true, 'user_id', v_uid);
  end if;

  v_blockers := private.account_deletion_blockers(v_uid);
  if pg_catalog.cardinality(v_blockers) > 0 then
    raise exception 'account_blocked: %', pg_catalog.array_to_string(v_blockers, ',')
      using errcode = 'P0001';
  end if;

  update public.profiles
  set display_name = 'Conta excluída',
      birth_date = null,
      guardian_name = null,
      guardian_contact = null,
      guardian_consent_at = null,
      gender = null,
      escape_experience = null,
      play_language = null,
      play_style = null,
      cpf = null,
      phone = null,
      username = null,
      device_install_id = null,
      show_in_room_ranking = false,
      avatar_url = null,
      deleted_at = pg_catalog.now()
  where id = v_uid;

  update public.group_members
  set display_name = 'Conta excluída'
  where user_id = v_uid;
  update public.waitlist
  set display_name = 'Conta excluída'
  where user_id = v_uid;
  update public.room_reviews
  set comment = ''
  where author_id = v_uid;
  -- Ranking de tempo: o nome sai e a linha deixa de ser pública.
  update public.room_time_members
  set label = 'Conta excluída',
      published = false
  where user_id = v_uid;
  update public.room_time_audit
  set before_state = private.scrub_time_members(before_state, v_uid),
      after_state = private.scrub_time_members(after_state, v_uid)
  where before_state::text like '%' || v_uid::text || '%'
     or after_state::text like '%' || v_uid::text || '%';

  delete from public.saved_cards where user_id = v_uid;
  delete from public.friendships
  where requester_id = v_uid or addressee_id = v_uid;
  delete from public.friend_invites where owner_id = v_uid;
  delete from public.crew_members where user_id = v_uid;
  delete from public.app_notices where user_id = v_uid;
  delete from public.venue_staff where user_id = v_uid;
  delete from public.profile_cpf_audit where user_id = v_uid;

  return pg_catalog.jsonb_build_object('ok', true, 'user_id', v_uid);
end;
$$;

revoke all on function public.export_my_data() from public, anon;
grant execute on function public.export_my_data() to authenticated;

revoke all on function public.delete_my_account(text) from public, anon;
grant execute on function public.delete_my_account(text) to authenticated;
