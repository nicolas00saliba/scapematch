#!/usr/bin/env bash
# Confere tool/sentry_sourcemaps.sh com um sentry-cli falso, sem rede.
set -euo pipefail

raiz="$(cd "$(dirname "$0")/.." && pwd)"
script="$raiz/tool/sentry_sourcemaps.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

falso="$tmp/sentry-cli-falso"
cat > "$falso" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$LOG_FALSO"
SH
chmod +x "$falso"

novo_build() {
  rm -rf "$tmp/app"
  mkdir -p "$tmp/app/build/web/assets"
  printf 'version: 0.1.0+7\n' > "$tmp/app/pubspec.yaml"
  printf 'js' > "$tmp/app/build/web/main.dart.js"
  printf '{}' > "$tmp/app/build/web/main.dart.js.map"
  printf '{}' > "$tmp/app/build/web/assets/outro.js.map"
  : > "$tmp/log"
}

# 1. Sem token: não chama o sentry-cli e apaga os .map.
novo_build
(cd "$tmp/app" && env -u SENTRY_AUTH_TOKEN SENTRY_RELEASE=abc SENTRY_CLI="$falso" LOG_FALSO="$tmp/log" \
  bash "$script" escapematch-app build/web) > "$tmp/saida"
grep -q 'SENTRY_AUTH_TOKEN ausente' "$tmp/saida"
[ ! -s "$tmp/log" ] || { echo "chamou o sentry-cli sem token" >&2; exit 1; }
[ -z "$(find "$tmp/app/build/web" -name '*.map')" ] || { echo ".map ficou na pasta" >&2; exit 1; }
[ "$(cat "$tmp/app/build/web/main.dart.js")" = js ] || { echo "main.dart.js mudou" >&2; exit 1; }

# 2. Com token: inject, upload com release, dist do pubspec e projeto; apaga os .map.
novo_build
(cd "$tmp/app" && SENTRY_AUTH_TOKEN=token-de-teste SENTRY_RELEASE=abc SENTRY_CLI="$falso" LOG_FALSO="$tmp/log" \
  bash "$script" escapematch-parceiro build/web) > "$tmp/saida"
grep -qx 'sourcemaps inject build/web' "$tmp/log"
grep -qx "sourcemaps upload --org escapematch --project escapematch-parceiro --release abc --url-prefix ~/ --dist 7 build/web" "$tmp/log"
[ -z "$(find "$tmp/app/build/web" -name '*.map')" ] || { echo ".map ficou depois do upload" >&2; exit 1; }
if grep -q token-de-teste "$tmp/saida" "$tmp/log"; then echo "token apareceu na saída" >&2; exit 1; fi

# 3. Com token e build sem --source-maps: só avisa, sai com 0.
novo_build
rm "$tmp/app/build/web/main.dart.js.map"
(cd "$tmp/app" && SENTRY_AUTH_TOKEN=token-de-teste SENTRY_RELEASE=abc SENTRY_CLI="$falso" LOG_FALSO="$tmp/log" \
  bash "$script" escapematch-app build/web) > "$tmp/saida"
grep -q '::warning::' "$tmp/saida"
[ ! -s "$tmp/log" ] || { echo "chamou o sentry-cli sem mapa" >&2; exit 1; }
[ -z "$(find "$tmp/app/build/web" -name '*.map')" ] || { echo ".map ficou sem main.dart.js.map" >&2; exit 1; }

# 3b. Sentry fora (inject ou upload falham): avisa, sai com 0 e apaga os .map.
cat > "$tmp/cli-quebrado" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$LOG_FALSO"
case "$1 $2" in
  "sourcemaps $FALHAR") exit 1 ;;
esac
SH
chmod +x "$tmp/cli-quebrado"
for etapa in inject upload; do
  novo_build
  (cd "$tmp/app" && SENTRY_AUTH_TOKEN=token-de-teste SENTRY_RELEASE=abc SENTRY_CLI="$tmp/cli-quebrado" \
    LOG_FALSO="$tmp/log" FALHAR="$etapa" bash "$script" escapematch-app build/web) > "$tmp/saida" \
    || { echo "falha no $etapa derrubou o script" >&2; exit 1; }
  grep -q "::warning::sentry-cli sourcemaps $etapa falhou" "$tmp/saida"
  [ -z "$(find "$tmp/app/build/web" -name '*.map')" ] || { echo ".map ficou depois da falha no $etapa" >&2; exit 1; }
  if grep -q token-de-teste "$tmp/saida" "$tmp/log"; then echo "token apareceu na saída" >&2; exit 1; fi
done

# 3c. sentry-cli inexistente (npx sem baixar): avisa e segue.
novo_build
(cd "$tmp/app" && SENTRY_AUTH_TOKEN=token-de-teste SENTRY_RELEASE=abc SENTRY_CLI="$tmp/nao-existe" \
  bash "$script" escapematch-app build/web) > "$tmp/saida" 2>/dev/null \
  || { echo "cli ausente derrubou o script" >&2; exit 1; }
grep -q '::warning::' "$tmp/saida"
[ -z "$(find "$tmp/app/build/web" -name '*.map')" ] || { echo ".map ficou com cli ausente" >&2; exit 1; }

# 4. Sem argumentos: uso.
if bash "$script" > /dev/null 2>&1; then echo "devia pedir argumentos" >&2; exit 1; fi

echo "sentry_sourcemaps.sh: ok"
