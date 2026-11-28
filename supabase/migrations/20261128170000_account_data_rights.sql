-- Direitos do titular de verdade: exportar os dados e excluir a conta.
--
-- Até aqui as telas "Meus dados" e "Pedir exclusão da conta" do jogador só
-- mexiam na memória do aparelho (a conta nunca era apagada e nada era
-- exportado). Agora:
--
--  * public.export_my_data() devolve, em jsonb, o que o servidor guarda da
--    própria conta: perfil, e-mail, CPF, sessões, pagamentos, pontos,
--    cartões salvos (só bandeira e final), aceites, avaliações, amigos,
--    faltas, check-ins, tempos de sala, fila de espera, denúncias, equipes,
--    indicações, presentes do passaporte e avisos. Só dados da própria conta;
--    de terceiros entra apenas o nome público do amigo.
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

create or replace function private.scrub_time_members(
  p_state jsonb,
  p_user uuid
)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select case
    when p_state is null
      or pg_catalog.jsonb_typeof(p_state -> 'members') is distinct from 'array'
    then p_state
    else pg_catalog.jsonb_set(
      p_state,
      '{members}',
      coalesce((
        select pg_catalog.jsonb_agg(
          case
            when e.item ->> 'user_id' = p_user::text
            then e.item || pg_catalog.jsonb_build_object(
              'label', 'Conta excluída',
              'published', false
            )
            else e.item
          end
          order by e.ord
        )
        from pg_catalog.jsonb_array_elements(p_state -> 'members')
          with ordinality as e(item, ord)
      ), '[]'::jsonb)
    )
  end;
$$;

revoke all on function private.scrub_time_members(jsonb, uuid)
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
    'friends', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'display_name', o.display_name,
        'username', o.username,
        'status', f.status,
        'direction', case when f.requester_id = v_uid then 'sent' else 'received' end,
        'since', f.created_at
      ) order by f.created_at)
      from public.friendships f
      join public.profiles o
        on o.id = case when f.requester_id = v_uid then f.addressee_id else f.requester_id end
      where (f.requester_id = v_uid or f.addressee_id = v_uid)
        and (f.status in ('pending', 'accepted') or f.blocked_by = v_uid)
    ), '[]'::jsonb),
    'absences', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'group_id', a.group_id,
        'venue', v.name,
        'marked_at', a.created_at
      ) order by a.created_at)
      from public.absences a
      left join public.venues v on v.id = a.venue_id
      where a.user_id = v_uid
    ), '[]'::jsonb),
    'checkins', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'group_id', k.group_id,
        'room', r.name,
        'venue', v.name,
        'marked_at', k.marked_at
      ) order by k.marked_at)
      from public.session_checkins k
      left join public.rooms r on r.id = k.room_id
      left join public.venues v on v.id = k.venue_id
      where k.user_id = v_uid
    ), '[]'::jsonb),
    'room_times', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'entry_id', e.id,
        'room', r.name,
        'group_name', e.group_name,
        'elapsed_seconds', e.elapsed_seconds,
        'escaped', e.escaped,
        'played_at', e.played_at,
        'label', m.label,
        'published', m.published
      ) order by e.played_at)
      from public.room_time_members m
      join public.room_time_entries e on e.id = m.entry_id
      left join public.rooms r on r.id = e.room_id
      where m.user_id = v_uid
    ), '[]'::jsonb),
    'waitlist', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'group_id', w.group_id,
        'display_name', w.display_name,
        'joined_at', w.joined_at,
        'offer_expires_at', w.offer_expires_at
      ) order by w.joined_at)
      from public.waitlist w
      where w.user_id = v_uid
    ), '[]'::jsonb),
    'review_reports', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'review_id', rr.review_id,
        'reason', rr.reason,
        'created_at', rr.created_at
      ) order by rr.created_at)
      from public.review_reports rr
      where rr.reporter_id = v_uid
    ), '[]'::jsonb),
    'crews', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'crew_id', c.id,
        'name', c.name,
        'my_status', cm.status,
        'created_by_me', c.created_by = v_uid,
        'joined_at', cm.created_at,
        'deleted_at', c.deleted_at
      ) order by cm.created_at)
      from public.crew_members cm
      join public.crews c on c.id = cm.crew_id
      where cm.user_id = v_uid
    ), '[]'::jsonb),
    'referral_codes', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'code', rc.code,
        'created_at', rc.created_at
      ) order by rc.created_at)
      from public.referral_codes rc
      where rc.owner_user_id = v_uid
    ), '[]'::jsonb),
    'referral_attributions', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'role', case when ra.subject_user_id = v_uid then 'indicado' else 'indicador' end,
        'code', ra.code,
        'status', ra.status,
        'starts_at', ra.starts_at,
        'ends_at', ra.ends_at,
        'created_at', ra.created_at
      ) order by ra.created_at)
      from public.referral_attributions ra
      where ra.subject_user_id = v_uid or ra.referrer_user_id = v_uid
    ), '[]'::jsonb),
    'passport_gifts', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'gift_id', g.gift_id,
        'code', g.code,
        'status', g.status,
        'delivered_at', g.delivered_at,
        'created_at', g.created_at
      ) order by g.created_at)
      from public.passport_gift_claims g
      where g.user_id = v_uid
    ), '[]'::jsonb),
    'notices', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'kind', n.kind,
        'title', n.title,
        'body', n.body,
        'group_id', n.group_id,
        'read_at', n.read_at,
        'created_at', n.created_at
      ) order by n.created_at)
      from public.app_notices n
      where n.user_id = v_uid
    ), '[]'::jsonb)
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

comment on function public.delete_my_account(text) is
  'Anonimiza a própria conta e apaga os dados só pessoais. Guarda o registro financeiro sem nome nem documento. O login sai pela função de borda delete-account.';

revoke all on function public.delete_my_account(text) from public, anon;
grant execute on function public.delete_my_account(text) to authenticated;
