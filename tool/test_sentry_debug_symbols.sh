#!/usr/bin/env bash
# Confere tool/sentry_debug_symbols.sh com um sentry-cli falso, sem rede.
set -euo pipefail

raiz="$(cd "$(dirname "$0")/.." && pwd)"
script="$raiz/tool/sentry_debug_symbols.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

falso="$tmp/sentry-cli-falso"
cat > "$falso" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$LOG_FALSO"
SH
chmod +x "$falso"
mkdir -p "$tmp/symbols"
printf 'simbolo\n' > "$tmp/symbols/app.android-arm64.symbols"

# Sem token: não chama o sentry-cli.
: > "$tmp/log"
(
  env -u SENTRY_AUTH_TOKEN SENTRY_CLI="$falso" LOG_FALSO="$tmp/log" \
    bash "$script" escapematch-app "$tmp/symbols"
) > "$tmp/saida"
grep -q 'SENTRY_AUTH_TOKEN ausente' "$tmp/saida"
grep -q 'O pacote segue' "$tmp/saida"
test ! -s "$tmp/log"

# Com token: sobe debug-files e não fala em publicar artefato.
: > "$tmp/log"
(
  SENTRY_AUTH_TOKEN=token-de-teste SENTRY_CLI="$falso" LOG_FALSO="$tmp/log" \
    bash "$script" escapematch-app "$tmp/symbols"
) > "$tmp/saida"
grep -q 'debug-files upload --org escapematch --project escapematch-app' "$tmp/log"
grep -q 'não entram no artefato público' "$tmp/saida"

echo "sentry_debug_symbols ok"
