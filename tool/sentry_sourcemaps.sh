#!/usr/bin/env bash
# Sobe os source maps de um build web do Flutter para o Sentry e tira os
# .map da pasta antes da publicação.
#
# uso: tool/sentry_sourcemaps.sh <projeto-sentry> <pasta-do-build>
#   ex.: tool/sentry_sourcemaps.sh escapematch-app build/app-root
#
# Precisa do build feito com --source-maps. Lê do ambiente:
#   SENTRY_AUTH_TOKEN  token de organização do Sentry (secret do GitHub).
#                      Sem ele, nada sobe e os .map só são apagados.
#   SENTRY_RELEASE     o mesmo release do --dart-define (github.sha).
#   SENTRY_ORG         padrão: escapematch
#   SENTRY_DIST        padrão: o número depois do + no version do pubspec
#                      da pasta atual (o sentry_flutter manda isso como dist).
#   SENTRY_CLI         comando do sentry-cli (padrão: npx fixado; os testes
#                      trocam por um falso).
# O token nunca é impresso.
set -euo pipefail

projeto="${1:-}"
pasta="${2:-}"
if [ -z "$projeto" ] || [ -z "$pasta" ] || [ ! -d "$pasta" ]; then
  echo "uso: $0 <projeto-sentry> <pasta-do-build>" >&2
  exit 1
fi

apagar_mapas() {
  find "$pasta" -name '*.map' -type f -delete
}

if [ -z "${SENTRY_AUTH_TOKEN:-}" ]; then
  echo "::notice::SENTRY_AUTH_TOKEN ausente: source maps de $projeto não subiram."
  apagar_mapas
  exit 0
fi

if [ ! -f "$pasta/main.dart.js.map" ]; then
  echo "::error::$pasta/main.dart.js.map não existe. O build precisa de --source-maps." >&2
  exit 1
fi

release="${SENTRY_RELEASE:-}"
if [ -z "$release" ]; then
  echo "::error::SENTRY_RELEASE vazio." >&2
  exit 1
fi

org="${SENTRY_ORG:-escapematch}"
dist="${SENTRY_DIST:-}"
if [ -z "$dist" ] && [ -f pubspec.yaml ]; then
  dist="$(sed -n 's/^version:[^+]*+\([0-9A-Za-z._-]*\).*$/\1/p' pubspec.yaml | head -n 1)"
fi

cli="${SENTRY_CLI:-npx --yes @sentry/cli@2.58.6}"

# Debug IDs casam o arquivo com o mapa sem depender da URL. O release e o
# dist também vão, para o caso de o evento chegar sem debug_meta.
$cli sourcemaps inject "$pasta"
args=(sourcemaps upload --org "$org" --project "$projeto" --release "$release" --url-prefix '~/')
if [ -n "$dist" ]; then
  args+=(--dist "$dist")
fi
$cli "${args[@]}" "$pasta"

apagar_mapas
echo "source maps de $projeto ($release) enviados."
