#!/bin/bash
# Aplica a main e só as migrations novas deste branch, depois executa o estorno.
# Não usa o socket local quando DATABASE_URL existe. Não cobra no PagBank.
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root"

if ! git cat-file -e origin/main^{commit} 2>/dev/null; then
  git fetch --no-tags origin main
fi

admin_psql() {
  if [[ -n "${DATABASE_URL:-}" ]]; then
    psql "${DATABASE_URL%/*}/postgres" -v ON_ERROR_STOP=1 "$@"
  else
    sudo -u postgres psql -d postgres -v ON_ERROR_STOP=1 "$@"
  fi
}

psql_db() {
  local db="$1"
  shift
  if [[ -n "${DATABASE_URL:-}" ]]; then
    psql "${DATABASE_URL%/*}/${db}" -v ON_ERROR_STOP=1 "$@"
  else
    sudo -u postgres psql -d "$db" -v ON_ERROR_STOP=1 "$@"
  fi
}

admin_psql -c "drop database if exists scapematch_from_main with (force);" >/dev/null
admin_psql -c "create database scapematch_from_main;" >/dev/null
psql_db scapematch_from_main -f "$root/supabase/tests/local_harness.sql" >/dev/null

while IFS= read -r path; do
  git show "origin/main:${path}" | psql_db scapematch_from_main -f - >/dev/null
done < <(git ls-tree -r --name-only origin/main supabase/migrations | sort)

# O mesmo SQL com outro prefixo de versão (nome alinhado ao banco remoto)
# não é migration nova. Reaplicar o CREATE em cima da main falha.
declare -A main_migration_blobs=()
while IFS= read -r blob; do
  [[ -n "$blob" ]] || continue
  main_migration_blobs["$blob"]=1
done < <(git ls-tree -r origin/main supabase/migrations | awk '{print $3}')

while IFS= read -r path; do
  [[ -n "$path" ]] || continue
  blob="$(git hash-object "$path")"
  if [[ -n "${main_migration_blobs[$blob]:-}" ]]; then
    echo "já aplicada na main, só o nome mudou: $path"
    continue
  fi
  psql_db scapematch_from_main -f "$root/$path" >/dev/null
done < <(comm -13 \
  <(git ls-tree -r --name-only origin/main supabase/migrations | sort) \
  <(printf '%s\n' supabase/migrations/*.sql | sed "s|^$root/||" | sort))

psql_db scapematch_from_main -f "$root/supabase/tests/test_adult_birth_default.sql" >/dev/null
psql_db scapematch_from_main -f "$root/supabase/tests/reward_reversal.sql" >/dev/null
admin_psql -c "drop database if exists scapematch_from_main with (force);" >/dev/null
echo "upgrade from main ok"
