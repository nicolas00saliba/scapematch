-- Auditoria de recompensas 15/12/2026.
-- 15/12/2026: inclui também as 5 funções do catálogo de casas.
-- 20261211184242_house_player_referral.sql só revogou de public. No Supabase
-- os default privileges do schema public dão EXECUTE direto a anon, então o
-- advisor anon_security_definer_function_executable lista estas funções.
-- Todas já barram anon por dentro (auth.uid() ou private.admin_require()),
-- então a mudança é só defesa em profundidade: nada que funciona hoje para
-- usuário logado muda. Não aplicado no remoto.

revoke execute on function public.ensure_house_referrer(text) from anon;
revoke execute on function public.my_house_referral_panel() from anon;
revoke execute on function public.set_house_referrer_payout(text, text, text, text) from anon;
revoke execute on function public.note_player_house_referral(uuid, text) from anon;
revoke execute on function public.admin_house_referral_payouts() from anon;
revoke execute on function public.admin_approve_house_referral_payout(uuid) from anon;
revoke execute on function public.admin_house_referral_settings() from anon;
revoke execute on function public.admin_set_house_referral_settings(integer, text, text, integer) from anon;

-- Catálogo de casas (15/12/2026, aprovado pelo Nícolas: incluir no PR #321).
-- Mesmo caso: as migrations 20261211150421, 20261211150644 e 20261211182635
-- só revogaram de public, e o default privilege do Supabase deixou EXECUTE
-- direto para anon. Nenhuma tela sem login chama estas 5 funções:
-- search_venue_catalog, suggest_catalog_matches e submit_catalog_claim não
-- aparecem em nenhum app, site ou edge function; request_catalog_play só é
-- chamada pelo app com sessão (sem sessão, a tela manda para o login);
-- admin_catalog_play_requests só é chamada pelo admin logado.
revoke execute on function public.search_venue_catalog(text) from anon;
revoke execute on function public.suggest_catalog_matches(text, text) from anon;
revoke execute on function public.submit_catalog_claim(uuid, text, text, text, numeric, text) from anon;
revoke execute on function public.request_catalog_play(uuid) from anon;
revoke execute on function public.admin_catalog_play_requests() from anon;
