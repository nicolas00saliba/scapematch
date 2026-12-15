-- 20261215100000_house_referral_revoke_anon.sql
-- Simula o default privilege do Supabase (EXECUTE para anon), reaplica a
-- migration e confere que anon perde o acesso e authenticated continua.
\set ON_ERROR_STOP on
begin;

grant execute on function public.ensure_house_referrer(text) to anon;
grant execute on function public.my_house_referral_panel() to anon;
grant execute on function public.set_house_referrer_payout(text, text, text, text) to anon;
grant execute on function public.note_player_house_referral(uuid, text) to anon;
grant execute on function public.admin_house_referral_payouts() to anon;
grant execute on function public.admin_approve_house_referral_payout(uuid) to anon;
grant execute on function public.admin_house_referral_settings() to anon;
grant execute on function public.admin_set_house_referral_settings(integer, text, text, integer) to anon;

-- Catálogo de casas (5 funções).
grant execute on function public.search_venue_catalog(text) to anon;
grant execute on function public.suggest_catalog_matches(text, text) to anon;
grant execute on function public.submit_catalog_claim(uuid, text, text, text, numeric, text) to anon;
grant execute on function public.request_catalog_play(uuid) to anon;
grant execute on function public.admin_catalog_play_requests() to anon;

\ir ../migrations/20261215100000_house_referral_revoke_anon.sql

do $$
declare
  v_fn text;
begin
  foreach v_fn in array array[
    'public.ensure_house_referrer(text)',
    'public.my_house_referral_panel()',
    'public.set_house_referrer_payout(text, text, text, text)',
    'public.note_player_house_referral(uuid, text)',
    'public.admin_house_referral_payouts()',
    'public.admin_approve_house_referral_payout(uuid)',
    'public.admin_house_referral_settings()',
    'public.admin_set_house_referral_settings(integer, text, text, integer)',
    'public.search_venue_catalog(text)',
    'public.suggest_catalog_matches(text, text)',
    'public.submit_catalog_claim(uuid, text, text, text, numeric, text)',
    'public.request_catalog_play(uuid)',
    'public.admin_catalog_play_requests()'
  ] loop
    if pg_catalog.has_function_privilege('anon', v_fn, 'execute') then
      raise exception 'anon ainda executa %', v_fn;
    end if;
    if not pg_catalog.has_function_privilege('authenticated', v_fn, 'execute') then
      raise exception 'authenticated perdeu %', v_fn;
    end if;
  end loop;
end $$;

rollback;
