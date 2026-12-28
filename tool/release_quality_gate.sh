#!/usr/bin/env bash
# Impede o pacote de release se análise ou testes falharem.
# Aceita CI verde no mesmo SHA (workflow CI + Edge functions).
# Sem isso, roda flutter analyze, flutter test e deno test.
#
# Variáveis opcionais para teste local, sem rede:
#   RELEASE_GATE_FLUTTER  comando flutter (padrão: flutter)
#   RELEASE_GATE_DENO     comando deno (padrão: deno)
#   RELEASE_GATE_SKIP_CI  1 pula a consulta ao GitHub
#   GH_TOKEN / GITHUB_TOKEN, GITHUB_SHA, GITHUB_REPOSITORY
set -euo pipefail

flutter_bin="${RELEASE_GATE_FLUTTER:-flutter}"
deno_bin="${RELEASE_GATE_DENO:-deno}"

ci_verde() {
  if [ "${RELEASE_GATE_SKIP_CI:-}" = "1" ]; then
    return 1
  fi
  local sha="${GITHUB_SHA:-}"
  local repo="${GITHUB_REPOSITORY:-}"
  local token="${GH_TOKEN:-${GITHUB_TOKEN:-}}"
  if [ -z "$sha" ] || [ -z "$repo" ] || [ -z "$token" ]; then
    return 1
  fi
  if ! command -v gh >/dev/null 2>&1; then
    return 1
  fi

  local workflow conclusao
  for workflow in ci.yml edge-functions.yml; do
    conclusao="$(
      GH_TOKEN="$token" gh run list \
        --repo "$repo" \
        --workflow "$workflow" \
        --commit "$sha" \
        --limit 20 \
        --json conclusion,status,headSha \
        --jq '[.[] | select(.headSha == "'"$sha"'" and .status == "completed")][0].conclusion // empty'
    )" || return 1
    if [ "$conclusao" != "success" ]; then
      return 1
    fi
  done
  return 0
}

if ci_verde; then
  echo "CI e Edge functions verdes no SHA ${GITHUB_SHA}. O pacote pode seguir."
  exit 0
fi

echo "CI do mesmo SHA ainda não está verde. Rodando análise e testes antes do pacote."

"$flutter_bin" analyze
"$flutter_bin" test
"$deno_bin" test --allow-read supabase/functions

echo "Análise e testes passaram. O pacote pode seguir."
