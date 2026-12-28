#!/usr/bin/env bash
# Impede o pacote de release se o CI do mesmo SHA não estiver verde.
# A execução mais recente de CI e de Edge functions precisa ter terminado
# com sucesso. Falha, cancelamento, execução em andamento ou erro ao
# consultar o GitHub bloqueiam o pacote. Sem execução, roda a suíte
# completa: jogador, Parceiro, Admin, Deno e SQL.
#
# Variáveis opcionais para teste local, sem rede:
#   RELEASE_GATE_FLUTTER  comando flutter (padrão: flutter)
#   RELEASE_GATE_DENO     comando deno (padrão: deno)
#   RELEASE_GATE_DART     comando dart (padrão: dart)
#   RELEASE_GATE_SQL      comando dos testes SQL
#   RELEASE_GATE_SKIP_CI  1 pula a consulta ao GitHub e roda a suíte
#   RELEASE_GATE_GH       comando gh (padrão: gh)
#   GH_TOKEN / GITHUB_TOKEN, GITHUB_SHA, GITHUB_REPOSITORY
set -euo pipefail

flutter_bin="${RELEASE_GATE_FLUTTER:-flutter}"
deno_bin="${RELEASE_GATE_DENO:-deno}"
dart_bin="${RELEASE_GATE_DART:-dart}"
gh_bin="${RELEASE_GATE_GH:-gh}"

# Imprime: success | failure | pending | missing
# Sai diferente de 0 se a consulta ao GitHub falhar.
estado_workflow() {
  local workflow="$1"
  local sha="$2"
  local repo="$3"
  local token="$4"
  local json latest status conclusao

  json="$(
    GH_TOKEN="$token" "$gh_bin" run list \
      --repo "$repo" \
      --workflow "$workflow" \
      --commit "$sha" \
      --limit 30 \
      --json conclusion,status,headSha,createdAt
  )" || return 1

  latest="$(
    printf '%s' "$json" | jq -c --arg sha "$sha" '
      [.[] | select(.headSha == $sha)]
      | sort_by(.createdAt)
      | last
      // empty
    '
  )" || return 1

  if [ -z "$latest" ] || [ "$latest" = "null" ]; then
    printf 'missing\n'
    return 0
  fi

  status="$(printf '%s' "$latest" | jq -r '.status // empty')"
  conclusao="$(printf '%s' "$latest" | jq -r '.conclusion // empty')"
  if [ "$status" != "completed" ]; then
    printf 'pending\n'
    return 0
  fi
  if [ "$conclusao" = "success" ]; then
    printf 'success\n'
    return 0
  fi
  printf 'failure\n'
}

consultar_ci() {
  if [ "${RELEASE_GATE_SKIP_CI:-}" = "1" ]; then
    printf 'missing\n'
    return 0
  fi

  local sha="${GITHUB_SHA:-}"
  local repo="${GITHUB_REPOSITORY:-}"
  local token="${GH_TOKEN:-${GITHUB_TOKEN:-}}"
  if [ -z "$sha" ] || [ -z "$repo" ] || [ -z "$token" ]; then
    echo "::error::Sem SHA, repositório ou token não dá para confirmar o CI. O pacote não sai." >&2
    return 1
  fi
  if ! command -v "$gh_bin" >/dev/null 2>&1; then
    echo "::error::gh ausente: não dá para consultar o CI. O pacote não sai." >&2
    return 1
  fi
  if ! command -v jq >/dev/null 2>&1; then
    echo "::error::jq ausente: não dá para ler o CI. O pacote não sai." >&2
    return 1
  fi

  local workflow estado viu_falha=0 viu_pendente=0 viu_ausente=0
  for workflow in ci.yml edge-functions.yml; do
    if ! estado="$(estado_workflow "$workflow" "$sha" "$repo" "$token")"; then
      echo "::error::Falha ao consultar $workflow no GitHub. O pacote não sai." >&2
      return 1
    fi
    case "$estado" in
      success) ;;
      failure)
        echo "::error::A execução mais recente de $workflow neste SHA não passou. O pacote não sai." >&2
        viu_falha=1
        ;;
      pending)
        echo "::error::A execução mais recente de $workflow neste SHA ainda não terminou. O pacote não sai." >&2
        viu_pendente=1
        ;;
      missing)
        viu_ausente=1
        ;;
      *)
        echo "::error::Estado inesperado de $workflow: $estado. O pacote não sai." >&2
        return 1
        ;;
    esac
  done

  if [ "$viu_falha" = "1" ] || [ "$viu_pendente" = "1" ]; then
    printf 'blocked\n'
    return 0
  fi
  if [ "$viu_ausente" = "1" ]; then
    printf 'missing\n'
    return 0
  fi
  printf 'success\n'
}

rodar_suite() {
  echo "Sem CI verde confirmado neste SHA. Rodando a suíte completa antes do pacote."

  "$flutter_bin" analyze
  "$flutter_bin" test

  (
    cd packages/dominio
    "$dart_bin" pub get
    "$dart_bin" analyze
    "$dart_bin" test
  )

  (
    cd apps/parceiro
    "$flutter_bin" pub get
    "$flutter_bin" analyze
    "$flutter_bin" test
  )

  (
    cd apps/admin
    "$flutter_bin" pub get
    "$flutter_bin" analyze
    "$flutter_bin" test
  )

  "$deno_bin" test --allow-read supabase/functions

  if [ -n "${RELEASE_GATE_SQL:-}" ]; then
    "$RELEASE_GATE_SQL"
  elif [ -n "${DATABASE_URL:-}" ]; then
    bash supabase/tests/run_local.sh
  elif command -v pg_isready >/dev/null 2>&1 && pg_isready >/dev/null 2>&1; then
    bash supabase/tests/run_local.sh
  else
    echo "::error::Testes SQL exigem Postgres ou CI verde neste SHA. O pacote não sai." >&2
    exit 1
  fi

  echo "Suíte completa passou. O pacote pode seguir."
}

consulta=0
estado="$(consultar_ci)" || consulta=$?
if [ "$consulta" -ne 0 ]; then
  exit 1
fi

case "$estado" in
  success)
    echo "CI e Edge functions verdes no SHA ${GITHUB_SHA}. O pacote pode seguir."
    exit 0
    ;;
  blocked)
    exit 1
    ;;
  missing)
    rodar_suite
    ;;
  *)
    echo "::error::Estado inesperado da consulta: $estado. O pacote não sai." >&2
    exit 1
    ;;
esac
