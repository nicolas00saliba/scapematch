#!/bin/bash
# Aplica as migrations num Postgres local e roda o teste de duplicata.
# Não fala com o projeto remoto.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
db="${PGDATABASE:-scapematch_duplicates}"

run() {
  if [[ -n "${DATABASE_URL:-}" ]]; then
    psql "$DATABASE_URL" -v ON_ERROR_STOP=1 "$@"
  else
    sudo -u postgres psql -d "$db" -v ON_ERROR_STOP=1 "$@"
  fi
}

if [[ -z "${DATABASE_URL:-}" ]]; then
  sudo -u postgres psql -d postgres -v ON_ERROR_STOP=1 \
    -c "drop database if exists ${db} with (force);"
  sudo -u postgres createdb "$db"
fi

run -f "$root/tests/local_harness.sql"
for migration in "$root"/migrations/*.sql; do
  echo "== $migration"
  run -f "$migration"
done
run -f "$root/tests/test_adult_birth_default.sql"
echo "test adult birth default ok"
run -f "$root/tests/venue_duplicates.sql"
echo "duplicatas ok"
run -f "$root/tests/groups_rls.sql"
echo "groups rls ok"
run -f "$root/tests/private_functions.sql"
echo "private functions ok"
run -f "$root/tests/saved_cards.sql"
echo "saved cards ok"
# supabase/migrations/20261128180000_server_side_adult_check.sql
run -f "$root/tests/server_side_adult_check.sql"
echo "server side adult check ok"
# supabase/migrations/20261129115713_birth_date_required_for_groups.sql
run -f "$root/tests/birth_date_required.sql"
echo "birth date required ok"
run -f "$root/tests/saved_cards_legacy.sql"
echo "saved cards legacy ok"
run -f "$root/tests/card_tokenize_limit.sql"
echo "card tokenize limit ok"
run -f "$root/tests/installment_quote_limit.sql"
echo "installment quote limit ok"
run -f "$root/tests/member_refund.sql"
echo "member refund ok"
run -f "$root/tests/card_token_crypto.sql"
echo "card token crypto ok"
run -f "$root/tests/commission_default_25.sql"
echo "commission default 25 ok"
run -f "$root/tests/wallet_commission.sql"
echo "wallet commission ok"
run -f "$root/tests/player_cpf.sql"
echo "player cpf ok"
run -f "$root/tests/private_usage.sql"
echo "private usage ok"
run -f "$root/tests/payment_transition.sql"
echo "payment transition ok"
run -f "$root/tests/payment_followups.sql"
echo "payment followups ok"
run -f "$root/tests/scape_points.sql"
echo "scape points ok"
run -f "$root/tests/cashback_draw.sql"
echo "cashback draw ok"
run -f "$root/tests/split_fixed.sql"
echo "split fixed ok"
run -f "$root/tests/reward_reversal.sql"
echo "reward reversal ok"
run -f "$root/tests/unpaid_release.sql"
echo "unpaid release ok"
bash "$root/tests/aggregated_reward_guard.sh"
run -f "$root/tests/ledger_permutations.sql"
echo "ledger permutations ok"
bash "$root/tests/upgrade_from_main.sh"
bash "$root/tests/rewards_concurrency.sh"
bash "$root/tests/payment_sessions.sh"
bash "$root/tests/rewards_regression.sh"
bash "$root/tests/rewards_upgrade.sh"
bash "$root/tests/clawback_race.sh"
run -f "$root/tests/empty_slot_permutations.sql"
echo "empty slot permutations ok"
run -f "$root/tests/admin_console.sql"
echo "admin console ok"
run -f "$root/tests/remove_room_session.sql"
echo "remove room session ok"
run -f "$root/tests/admin_aal2_venue.sql"
echo "admin aal2 venue ok"
run -f "$root/tests/admin_aal2_remaining.sql"
echo "admin aal2 remaining ok"
run -f "$root/tests/group_band.sql"
echo "group band ok"
run -f "$root/tests/free_slot_points.sql"
echo "free slot points ok"
run -f "$root/tests/pg_net_extensions.sql"
echo "pg_net schema ok"
bash "$root/tests/pg_net_move.sh"
run -f "$root/tests/room_reviews.sql"
echo "room reviews ok"
bash "$root/tests/room_review_rollup_race.sh"
run -f "$root/tests/room_time_ranking.sql"
echo "room time ranking ok"
run -f "$root/tests/room_passport.sql"
echo "room passport ok"
run -f "$root/tests/session_checkin_qr.sql"
echo "session check-in qr ok"
run -f "$root/tests/venue_withdrawals.sql"
echo "venue withdrawals ok"
run -f "$root/tests/payments_readiness.sql"
echo "payments readiness ok"
run -f "$root/tests/cron_vault_secret.sql"
echo "cron vault secret ok"
run -f "$root/tests/admin_payments.sql"
echo "admin payments ok"
run -f "$root/tests/ledger_reconcile.sql"
echo "ledger reconcile ok"
# supabase/migrations/20261113200000_venue_claim_official.sql
run -f "$root/tests/venue_claim_official.sql"
echo "venue claim official ok"
run -f "$root/tests/pagbank_signup.sql"
echo "pagbank signup ok"
# supabase/migrations/20261124190000_test_accounts.sql
run -f "$root/tests/test_accounts.sql"
echo "test accounts ok"
# supabase/migrations/20261124195000_reward_rules_20261124.sql
run -f "$root/tests/reward_rules_20261124.sql"
echo "reward rules 20261124 ok"
run -f "$root/tests/platform_cac.sql"
echo "platform cac ok"
run -f "$root/tests/reward_rules_public.sql"
echo "reward rules public ok"
# supabase/migrations/20261124223000_test_account_duplicate_exception.sql
run -f "$root/tests/test_account_duplicate_exception.sql"
echo "test account duplicate exception ok"
# supabase/migrations/20261124230000_first_session_discount.sql
run -f "$root/tests/first_session_discount.sql"
echo "first session discount ok"
# supabase/migrations/20261125120937_reward_audit_20261125.sql
run -f "$root/tests/reward_audit_20261125.sql"
echo "reward audit 20261125 ok"
run -f "$root/tests/venue_open_schedule.sql"
echo "venue open schedule ok"
run -f "$root/tests/paid_seat_count.sql"
echo "paid seat count ok"
bash "$root/tests/paid_seat_race.sh"
run -f "$root/tests/refund_fee.sql"
echo "refund fee ok"
# supabase/migrations/20261125163530_pagbank_trigger_search_path.sql
run -f "$root/tests/pagbank_trigger_search_path.sql"
echo "pagbank trigger search_path ok"
# supabase/migrations/20261125182808_admin_operations.sql
run -f "$root/tests/admin_operations.sql"
echo "admin operations ok"
# supabase/migrations/20261125182816_admin_money.sql
run -f "$root/tests/admin_money.sql"
echo "admin money ok"
# supabase/migrations/20261125182826_admin_people.sql
run -f "$root/tests/admin_people.sql"
echo "admin people ok"
# supabase/migrations/20261125182833_admin_reports.sql
run -f "$root/tests/admin_reports.sql"
echo "admin reports ok"
# supabase/migrations/20261125201906_custody_after_session.sql
run -f "$root/tests/custody_after_session.sql"
echo "custody after session ok"
# supabase/migrations/20261208144247_reservation_balance.sql
run -f "$root/tests/reservation_balance.sql"
echo "reservation balance ok"
run -f "$root/tests/eliminar_provedor_antigo.sql"
echo "eliminar provedor antigo ok"
# supabase/migrations/20261126194154_pagbank_conta_unica.sql
run -f "$root/tests/pagbank_conta_unica.sql"
echo "pagbank conta unica ok"
bash "$root/tests/pagbank_disconnect_race.sh"
# supabase/migrations/20261126223756_brazilian_municipalities.sql
run -f "$root/tests/brazilian_municipalities.sql"
echo "brazilian municipalities ok"
# supabase/migrations/20261126223508_admin_casa_campos.sql
run -f "$root/tests/admin_casa_campos.sql"
echo "admin casa campos ok"
# supabase/migrations/20261127170000_venue_referral_code_por_unidade.sql
run -f "$root/tests/venue_referral_code_por_unidade.sql"
echo "venue referral code por unidade ok"
# supabase/migrations/20261127180000_unidades_desativar.sql
run -f "$root/tests/unidades_desativar.sql"
echo "unidades desativar ok"
# supabase/migrations/20261127190000_pagbank_e_documento_por_dono.sql
run -f "$root/tests/pagbank_e_documento_por_dono.sql"
echo "pagbank e documento por dono ok"
# supabase/migrations/20261127200000_admin_unidades.sql
run -f "$root/tests/admin_unidades.sql"
echo "admin unidades ok"
# supabase/migrations/20261128110000_referral_same_owner.sql
run -f "$root/tests/referral_same_owner.sql"
echo "referral same owner ok"
# supabase/migrations/20261128140000_partner_invites_rpc.sql
run -f "$root/tests/partner_invites_rpc.sql"
echo "partner invites rpc ok"
# supabase/migrations/20261129115704_partner_invite_entropy.sql
run -f "$root/tests/partner_invite_entropy.sql"
echo "partner invite entropy ok"
# supabase/migrations/20261128170000_account_data_rights.sql
run -f "$root/tests/account_data_rights.sql"
echo "account data rights ok"

# supabase/migrations/20261209120000_news_source_url_http_check.sql
run -f "$root/tests/news_source_url_http_check.sql"
echo "news source url http check ok"

# supabase/migrations/20261211143000_guest_charge_is_not_host_seat.sql
run -f "$root/tests/guest_charge_seat.sql"
echo "guest charge seat ok"

# supabase/migrations/20261214180000_cancel_guest_seat.sql
run -f "$root/tests/cancel_guest_seat.sql"
echo "cancel guest seat ok"

# supabase/migrations/20261211150435_partner_review_guard.sql
run -f "$root/tests/partner_review.sql"
echo "partner review ok"

# supabase/migrations/20261211182635_catalog_play_requests.sql
run -f "$root/tests/catalog_play_requests.sql"
echo "catalog play requests ok"

# supabase/migrations/20261211184242_house_player_referral.sql
run -f "$root/tests/house_player_referral.sql"
echo "house player referral ok"

# supabase/migrations/20261212160807_20261211210000_house_referral_mail.sql
run -f "$root/tests/house_referral_mail.sql"
echo "house referral mail ok"

# supabase/migrations/20261215100000_house_referral_revoke_anon.sql
run -f "$root/tests/house_referral_revoke_anon.sql"
echo "house referral revoke anon ok"

# supabase/migrations/20261216143000_bot_readonly_revoke_secrets.sql
run -f "$root/tests/bot_readonly_secrets.sql"
echo "bot readonly secrets ok"

# supabase/migrations/20261216232804_20261216190000_adopt_precreated_venue.sql
run -f "$root/tests/adopt_precreated_venue.sql"
echo "adopt precreated venue ok"

# supabase/migrations/20261217174922_20261217170000_claim_keeps_fiscal.sql
run -f "$root/tests/claim_keeps_fiscal.sql"
echo "claim keeps fiscal ok"

# supabase/migrations/20261217235300_20261217220000_profile_avatars.sql
# supabase/migrations/20261220112939_20261219210000_profile_avatar_grants.sql
run -f "$root/tests/profile_avatars.sql"
echo "profile avatars ok"

# supabase/migrations/20261219195044_20261218203000_offstation_adrena.sql
run -f "$root/tests/offstation_calendar.sql"
echo "offstation calendar ok"

# supabase/migrations/20261219234237_20261219223000_venue_covers.sql
run -f "$root/tests/venue_covers.sql"
echo "venue covers ok"

# supabase/migrations/20261228130000_venue_covers_write.sql
run -f "$root/tests/venue_covers_write.sql"
echo "venue covers write ok"

# supabase/migrations/20261227160000_group_entry_filters.sql
run -f "$root/tests/group_entry_filters.sql"
echo "group entry filters ok"

# supabase/migrations/20261227164000_news_event_fields.sql
# supabase/migrations/20261227165000_sixty_minutes_precreate.sql
run -f "$root/tests/news_events_sixty.sql"
echo "news events sixty ok"
run -f "$root/tests/sixty_minutes_coords.sql"
echo "sixty minutes coords ok"
# supabase/migrations/20261228114500_sixty_minutes_catalog_ribeirao.sql
run -f "$root/tests/sixty_minutes_catalog_ribeirao.sql"
echo "sixty minutes catalog ribeirao ok"
# supabase/migrations/20261228123000_sixty_minutes_cancel_6h.sql
run -f "$root/tests/sixty_minutes_cancel_6h.sql"
echo "sixty minutes cancel 6h ok"
# supabase/migrations/20261228163805_20261228130100_user_reports.sql
run -f "$root/tests/user_reports.sql"
echo "user reports ok"
run -f "$root/tests/user_reports_account_deletion.sql"
echo "user reports account deletion ok"
# supabase/migrations/20261228130200_app_min_versions.sql
run -f "$root/tests/app_min_versions.sql"
echo "app min versions ok"
# supabase/migrations/20261228144639_20261228130300_player_action_rate_limits.sql
run -f "$root/tests/player_action_rate_limits.sql"
echo "player action rate limits ok"
bash "$root/tests/player_action_rate_limits_race.sh"
# supabase/migrations/20261228163822_20261228140000_user_report_block_guards.sql
run -f "$root/tests/user_report_block_guards.sql"
echo "user report block guards ok"
run -f "$root/tests/user_report_block_offer_update.sql"
echo "user report block offer update ok"
# supabase/migrations/20261229190000_network_unit_claim.sql
run -f "$root/tests/network_unit_claim.sql"
echo "network unit claim ok"
run -f "$root/tests/network_unit_claim_guards.sql"
echo "network unit claim guards ok"
# supabase/migrations/20261228144651_20261228162000_friend_request_status.sql
run -f "$root/tests/player_action_rate_limit_failures.sql"
echo "player action rate limit failures ok"
# supabase/migrations/20261229120000_minimum_age_13_guardian.sql
run -f "$root/tests/minimum_age_13_guardian.sql"
echo "minimum age 13 guardian ok"
run -f "$root/tests/guardian_consent_server_time.sql"
echo "guardian consent server time ok"
# supabase/migrations/20261230150000_group_members_rls.sql
# supabase/migrations/20261230180000_group_members_public_rpc.sql
run -f "$root/tests/group_members_rls.sql"
echo "group members rls ok"
# supabase/migrations/20261230200000_network_unit_house.sql
run -f "$root/tests/network_unit_house.sql"
echo "network unit house ok"
# supabase/migrations/20261230201000_network_unit_house_rules.sql
run -f "$root/tests/network_unit_house_rules.sql"
echo "network unit house rules ok"
# supabase/migrations/20261231120000_group_members_admin_aal2.sql
run -f "$root/tests/group_members_admin_aal2.sql"
echo "group members admin aal2 ok"
# supabase/migrations/20270101133000_mask_minor_members.sql
run -f "$root/tests/group_members_minors.sql"
echo "group members minors ok"
# supabase/migrations/20270101160000_avatars_random_object_names.sql
run -f "$root/tests/avatars_random_names.sql"
echo "avatars random names ok"
# Fase 2 (supabase/migrations_fase2): só vai ao remoto depois do app 1.0.2
# nas lojas. Aplicada aqui por último, depois dos testes das migrations já
# aplicadas, que ainda usam avatar.jpg como fixture.
for migration in "$root"/migrations_fase2/*.sql; do
  echo "== $migration"
  run -f "$migration"
done
run -f "$root/tests/avatars_phase2.sql"
echo "avatars phase 2 ok"
