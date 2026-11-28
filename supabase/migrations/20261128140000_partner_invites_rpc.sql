-- Convites de parceiro deixam de ser listáveis.
--
-- A policy invites_read deixava o anon (e qualquer conta logada) ler o
-- code, o label, a cidade e o selo de todo convite ativo. Quem lia a lista
-- usava um código como "ninja-cwb" e se cadastrava com o selo
-- "Parceira Fundadora". Agora a tabela só abre para o admin com MFA
-- (aal2). O cadastro do Parceiro valida UM código por chamada, pela função
-- public.check_partner_invite, que devolve só se vale, o selo e o id do
-- convite (o id vai em venues.invite_id e o venues_guard continua
-- conferindo convite ativo no insert). Não há como listar códigos.
--
-- A casa se cadastra depois do login, então só authenticated executa a
-- função. Cada conta tem no máximo 10 códigos errados por hora; passando
-- disso a função recusa com too_many_attempts, até para código certo.
-- Os convites que já existem não mudam.

drop policy if exists invites_read on public.partner_invites;
create policy invites_read on public.partner_invites
  for select to authenticated
  using ((select private.is_admin_aal2()));

revoke select on public.partner_invites from anon;

create table private.partner_invite_failures (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default pg_catalog.now()
);

create index partner_invite_failures_user_time
  on private.partner_invite_failures (user_id, created_at);

alter table private.partner_invite_failures enable row level security;

revoke all on table private.partner_invite_failures
  from public, anon, authenticated, service_role;

drop function if exists public.check_partner_invite(text);

create function public.check_partner_invite(p_code text)
returns table (valid boolean, badge text, invite_id uuid)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_code text := pg_catalog.lower(pg_catalog.btrim(coalesce(p_code, '')));
  v_id uuid;
  v_badge text;
  v_failures integer;
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;

  select pg_catalog.count(*)
    into v_failures
  from private.partner_invite_failures f
  where f.user_id = v_user
    and f.created_at > pg_catalog.now() - interval '1 hour';
  if v_failures >= 10 then
    raise exception 'too_many_attempts'
      using errcode = 'P0001',
            detail = 'no máximo 10 códigos errados por hora';
  end if;

  if v_code <> '' and pg_catalog.char_length(v_code) <= 64 then
    select i.id, i.badge
      into v_id, v_badge
    from public.partner_invites i
    where i.code = v_code
      and i.active;
  end if;

  if v_id is null then
    delete from private.partner_invite_failures f
    where f.user_id = v_user
      and f.created_at <= pg_catalog.now() - interval '1 day';
    insert into private.partner_invite_failures (user_id) values (v_user);
  end if;

  return query select v_id is not null, v_badge, v_id;
end;
$$;

comment on function public.check_partner_invite(text) is
  'Valida um código de convite de parceiro para quem está logado. Devolve valid, badge e invite_id; nunca lista convites. Até 10 erros por hora por conta.';

revoke all on function public.check_partner_invite(text) from public, anon;
grant execute on function public.check_partner_invite(text) to authenticated, service_role;
