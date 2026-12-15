-- Auditoria de recompensas 15/12/2026.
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
