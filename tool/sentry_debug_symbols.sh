#!/usr/bin/env bash
# Envia ao Sentry os símbolos Dart gerados por --split-debug-info.
# Não publica os símbolos como artefato e não imprime o token.
#
# uso: tool/sentry_debug_symbols.sh <projeto-sentry> <pasta-dos-simbolos>
#
#   SENTRY_AUTH_TOKEN  token já usado nos source maps da web.
#                      Sem ele, nada sobe.
#   SENTRY_ORG         padrão: escapematch
#   SENTRY_CLI         padrão: npx --yes @sentry/cli@2.58.6
set -euo pipefail

projeto="${1:-}"
pasta="${2:-}"
if [ -z "$projeto" ] || [ -z "$pasta" ]; then
  echo "uso: $0 <projeto-sentry> <pasta-dos-simbolos>" >&2
  exit 1
fi

if [ ! -d "$pasta" ]; then
  echo "::warning::Pasta de símbolos $pasta não existe. Nada foi enviado ao Sentry."
  exit 0
fi

if [ -z "${SENTRY_AUTH_TOKEN:-}" ]; then
  echo "::warning::SENTRY_AUTH_TOKEN ausente: os símbolos de $projeto ficam só neste runner e não sobem ao Sentry. O pacote segue. Sem o token, um crash ofuscado chega sem stack legível."
  exit 0
fi

cli="${SENTRY_CLI:-npx --yes @sentry/cli@2.58.6}"
org="${SENTRY_ORG:-escapematch}"

if ! $cli debug-files upload --org "$org" --project "$projeto" "$pasta"; then
  echo "::warning::sentry-cli debug-files upload falhou para $projeto. O pacote segue sem símbolos no Sentry."
  exit 0
fi

echo "símbolos de $projeto enviados ao Sentry. Eles não entram no artefato público."
