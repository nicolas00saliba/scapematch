#!/bin/bash
# Duas sessões pedem o 11º grupo ao mesmo tempo. A trava deixa passar só
# uma. Sem a trava as duas leriam 10 e as duas entrariam.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
db="${PGDATABASE:-scapematch_duplicates}"

psql_db() {
  if [[ -n "${DATABASE_URL:-}" ]]; then
    psql "$DATABASE_URL" -v ON_ERROR_STOP=1 "$@"
  else
    sudo -u postgres psql -d "$db" -v ON_ERROR_STOP=1 "$@"
  fi
}

psql_db <<'SQL'
insert into auth.users (id, email, raw_user_meta_data)
values
  ('b2000000-0000-4000-8000-000000000001', 'corrida-limite@example.com',
    pg_catalog.jsonb_build_object(
      'display_name', 'Corrida Limite',
      'birth_date', ((now() at time zone 'America/Sao_Paulo')::date - interval '30 years')::date::text
    )),
  ('b2000000-0000-4000-8000-000000000002', 'dona-corrida@example.com',
    pg_catalog.jsonb_build_object(
      'display_name', 'Dona Corrida',
      'birth_date', ((now() at time zone 'America/Sao_Paulo')::date - interval '34 years')::date::text
    ));

insert into public.venues (
  id, owner_id, city_id, name, neighborhood, street_address, address_number,
  postal_code, latitude, longitude, income_value, document_kind,
  document_number, phone, status, pagbank_account_id
) values (
  'b2a00000-0000-4000-8000-000000000001',
  'b2000000-0000-4000-8000-000000000002',
  'curitiba', 'Casa Corrida Limite', 'Centro', 'Rua Corrida', '11', '80020011',
  -25.43, -49.27, 5000, 'cnpj', '28130000000272', '41988883002', 'approved',
  'wal_teste_corrida'
);

insert into public.rooms (
  id, venue_id, name, theme, capacity, minimum_players, duration_minutes,
  difficulty, price_cents
) values (
  'b2b00000-0000-4000-8000-000000000001',
  'b2a00000-0000-4000-8000-000000000001',
  'Sala Corrida', '', 6, 2, 60, 'medium', 9000
);

insert into public.room_sessions (id, room_id, starts_at, availability)
values
  ('b2c00000-0000-4000-8000-000000000001', 'b2b00000-0000-4000-8000-000000000001', '2038-02-01 18:00:00+00', 'partner_grid'),
  ('b2c00000-0000-4000-8000-000000000002', 'b2b00000-0000-4000-8000-000000000001', '2038-02-02 18:00:00+00', 'partner_grid');

insert into public.player_action_attempts (actor_id, action, attempted_at)
select 'b2000000-0000-4000-8000-000000000001', 'create_group', pg_catalog.now()
from generate_series(1, 10);
SQL

run_create() {
  local session="$1"
  local out="$2"
  psql_db >"$out" 2>&1 <<SQL || true
begin;
select set_config('request.jwt.claim.sub', 'b2000000-0000-4000-8000-000000000001', true);
set local role authenticated;
select public.create_group('${session}', 4, '', 2);
commit;
SQL
}

run_create 'b2c00000-0000-4000-8000-000000000001' /tmp/scapematch-rate-a.log &
pid_a=$!
run_create 'b2c00000-0000-4000-8000-000000000002' /tmp/scapematch-rate-b.log &
pid_b=$!
wait "$pid_a" || true
wait "$pid_b" || true

ok_count="$(grep -c 'b2' /tmp/scapematch-rate-a.log /tmp/scapematch-rate-b.log | awk -F: '{s+=$2} END {print s+0}')"
limit_count="$(grep -c 'limite de grupos desta hora' /tmp/scapematch-rate-a.log /tmp/scapematch-rate-b.log | awk -F: '{s+=$2} END {print s+0}')"

if [[ "$limit_count" -lt 1 ]]; then
  echo "a corrida não mostrou o limite"
  echo "--- a ---"
  cat /tmp/scapematch-rate-a.log
  echo "--- b ---"
  cat /tmp/scapematch-rate-b.log
  exit 1
fi

created="$(psql_db -At -c "select count(*) from public.groups where created_by = 'b2000000-0000-4000-8000-000000000001' and cancelled_at is null")"
if [[ "$created" != "1" && "$created" != "0" ]]; then
  echo "a corrida criou $created grupos, esperado no máximo 1"
  exit 1
fi
# Com 10 tentativas já gravadas, nenhuma das duas pode criar.
if [[ "$created" != "0" ]]; then
  echo "a corrida criou grupo acima do limite"
  exit 1
fi

echo "player action rate limits race ok"
