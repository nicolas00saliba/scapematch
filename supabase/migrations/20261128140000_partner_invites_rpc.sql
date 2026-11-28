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

drop policy if exists invites_read on public.partner_invites;
create policy invites_read on public.partner_invites
  for select to authenticated
  using ((select private.is_admin_aal2()));

revoke select on public.partner_invites from anon;

create or replace function public.check_partner_invite(p_code text)
returns table (valid boolean, badge text, invite_id uuid)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_code text := pg_catalog.lower(pg_catalog.btrim(coalesce(p_code, '')));
  v_id uuid;
  v_badge text;
begin
  if v_code <> '' and pg_catalog.char_length(v_code) <= 64 then
    select i.id, i.badge
      into v_id, v_badge
    from public.partner_invites i
    where i.code = v_code
      and i.active;
  end if;
  return query select v_id is not null, v_badge, v_id;
end;
$$;

comment on function public.check_partner_invite(text) is
  'Valida um código de convite de parceiro. Devolve valid, badge e invite_id; nunca lista convites.';

revoke all on function public.check_partner_invite(text) from public;
grant execute on function public.check_partner_invite(text) to anon, authenticated, service_role;
