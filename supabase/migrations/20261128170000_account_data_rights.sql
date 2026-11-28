-- Direitos do titular de verdade: exportar os dados e excluir a conta.
--
-- Até aqui as telas "Meus dados" e "Pedir exclusão da conta" do jogador só
-- mexiam na memória do aparelho (a conta nunca era apagada e nada era
-- exportado). Agora:
--
--  * public.export_my_data() devolve, em jsonb, o que o servidor guarda da
--    própria conta: perfil, e-mail, CPF, sessões, pagamentos, pontos,
--    cartões salvos (só bandeira e final), aceites e avaliações.
--  * public.delete_my_account(p_confirm) anonimiza o perfil e apaga o que é
--    só pessoal (cartões salvos, amigos, avisos, convites de amizade,
--    comentários de avaliação). Pagamento, extrato de pontos e aceites
--    ficam, sem nome nem documento, porque a lei manda guardar o registro
--    financeiro e fiscal (LGPD, art. 16, I). A conta fica marcada com
--    deleted_at (sem entrar em grupo nem criar grupo) e a função de borda delete-account tira o login do
--    Auth. Não apaga quem tem casa, sessão futura, pagamento em aberto ou
--    estorno pendente: a função diz o que falta.
--
-- Só authenticated executa. Nada aqui muda dados de outra conta.

alter table public.profiles
  add column if not exists deleted_at timestamptz;

-- Conta excluída não entra em grupo nem cria grupo, como a suspensa.
create or replace function private.reject_suspended_player()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid;
  v_row jsonb := pg_catalog.to_jsonb(new);
begin
  v_user := (
    v_row ->> case when tg_table_name = 'groups' then 'created_by' else 'user_id' end
  )::uuid;
  if v_user is not null and exists (
    select 1 from public.profiles
    where id = v_user
      and (suspended_at is not null or deleted_at is not null)
  ) then
    raise exception 'conta suspensa' using errcode = '42501';
  end if;
  return new;
end;
$$;

create or replace function private.account_deletion_blockers(p_user uuid)
returns text[]
language sql
stable
security definer
set search_path = ''
as $$
  select pg_catalog.array_remove(array[
    case when exists (
      select 1 from public.venues v
      where v.owner_id = p_user
        and v.deactivated_at is null
        and v.status in ('pending', 'approved')
    ) then 'owns_venue' end,
    case when exists (
      select 1
      from public.group_members m
      join public.groups g on g.id = m.group_id
      where m.user_id = p_user
        and m.attendance <> 'cancelled'
        and g.cancelled_at is null
        and g.starts_at > pg_catalog.now()
    ) then 'upcoming_session' end,
    case when exists (
      select 1 from public.payment_charges c
      where c.user_id = p_user
        and c.status in ('creating', 'pending', 'authorized')
    ) then 'open_payment' end,
    case when exists (
      select 1 from public.member_refund_queue q
      where q.user_id = p_user and q.status in ('queued', 'processing')
    ) or exists (
      select 1 from public.group_members m
      where m.user_id = p_user
        and m.refund_status in ('pending', 'refund_pending')
    ) then 'pending_refund' end
  ], null);
$$;

revoke all on function private.account_deletion_blockers(uuid)
  from public, anon, authenticated;

create or replace function public.export_my_data()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_result jsonb;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  select pg_catalog.jsonb_build_object(
    'generated_at', pg_catalog.now(),
    'account', (
      select pg_catalog.jsonb_build_object(
        'id', p.id,
        'email', u.email,
        'display_name', p.display_name,
        'username', p.username,
        'birth_date', p.birth_date,
        'cpf', p.cpf,
        'phone', p.phone,
        'created_at', p.created_at,
        'suspended_at', p.suspended_at,
        'deleted_at', p.deleted_at
      )
      from public.profiles p
      left join auth.users u on u.id = p.id
      where p.id = v_uid
    ),
    'sessions', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'group_id', m.group_id,
        'room', r.name,
        'venue', v.name,
        'starts_at', g.starts_at,
        'attendance', m.attendance,
        'payment_status', m.payment_status,
        'refund_status', m.refund_status,
        'joined_at', m.joined_at
      ) order by m.joined_at)
      from public.group_members m
      join public.groups g on g.id = m.group_id
      left join public.rooms r on r.id = g.room_id
      left join public.venues v on v.id = g.venue_id
      where m.user_id = v_uid
    ), '[]'::jsonb),
    'payments', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'id', c.id,
        'group_id', c.group_id,
        'amount_cents', c.amount_cents,
        'billing_type', c.billing_type,
        'status', c.status,
        'points_redeemed', c.points_redeemed,
        'created_at', c.created_at,
        'paid_at', c.paid_at,
        'refunded_at', c.refunded_at
      ) order by c.created_at)
      from public.payment_charges c
      where c.user_id = v_uid
    ), '[]'::jsonb),
    'points', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'kind', e.kind,
        'program', e.program,
        'points', e.points,
        'amount_cents', e.amount_cents,
        'created_at', e.created_at
      ) order by e.created_at)
      from public.scape_point_entries e
      where e.user_id = v_uid
    ), '[]'::jsonb),
    'saved_cards', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'brand', s.brand,
        'last4', s.last4,
        'created_at', s.created_at,
        'deactivated_at', s.deactivated_at
      ) order by s.created_at)
      from public.saved_cards s
      where s.user_id = v_uid
    ), '[]'::jsonb),
    'terms_accepted', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'audience', t.audience,
        'document', t.document_code,
        'version', t.document_version,
        'accepted_at', t.accepted_at
      ) order by t.accepted_at)
      from public.terms_acceptances t
      where t.user_id = v_uid
    ), '[]'::jsonb),
    'reviews', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'group_id', w.group_id,
        'overall', w.overall,
        'comment', w.comment,
        'created_at', w.created_at
      ) order by w.created_at)
      from public.room_reviews w
      where w.author_id = v_uid
    ), '[]'::jsonb),
    'friends', (
      select pg_catalog.count(*)
      from public.friendships f
      where (f.requester_id = v_uid or f.addressee_id = v_uid)
        and f.status = 'accepted'
    ),
    'absences', (
      select pg_catalog.count(*) from public.absences a where a.user_id = v_uid
    )
  ) into v_result;
  return v_result;
end;
$$;

comment on function public.export_my_data() is
  'Exporta os dados da própria conta (LGPD, acesso e portabilidade).';

revoke all on function public.export_my_data() from public, anon;
grant execute on function public.export_my_data() to authenticated;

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
      cpf = null,
      phone = null,
      username = null,
      device_install_id = null,
      show_in_room_ranking = false,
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

comment on function public.delete_my_account(text) is
  'Anonimiza a própria conta e apaga os dados só pessoais. Guarda o registro financeiro sem nome nem documento. O login sai pela função de borda delete-account.';

revoke all on function public.delete_my_account(text) from public, anon;
grant execute on function public.delete_my_account(text) to authenticated;
