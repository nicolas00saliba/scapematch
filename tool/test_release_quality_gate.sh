#!/usr/bin/env bash
# Falha de teste impede o passo seguinte, que faria o papel do build.
# A suíte local inclui Parceiro, Admin, Deno e SQL.
set -euo pipefail

raiz="$(cd "$(dirname "$0")/.." && pwd)"
gate="$raiz/tool/release_quality_gate.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

flutter_ok="$tmp/flutter-ok"
flutter_teste_ruim="$tmp/flutter-teste-ruim"
deno_ok="$tmp/deno-ok"
dart_ok="$tmp/dart-ok"
sql_ok="$tmp/sql-ok"
cat > "$flutter_ok" <<'SH'
#!/usr/bin/env bash
echo "flutter $*" >> "$LOG"
exit 0
SH
cat > "$flutter_teste_ruim" <<'SH'
#!/usr/bin/env bash
echo "flutter $*" >> "$LOG"
if [ "${1:-}" = "test" ]; then
  echo "teste falhou de propósito" >&2
  exit 1
fi
exit 0
SH
cat > "$deno_ok" <<'SH'
#!/usr/bin/env bash
echo "deno $*" >> "$LOG"
exit 0
SH
cat > "$dart_ok" <<'SH'
#!/usr/bin/env bash
echo "dart $*" >> "$LOG"
exit 0
SH
cat > "$sql_ok" <<'SH'
#!/usr/bin/env bash
echo "sql" >> "$LOG"
exit 0
SH
chmod +x "$flutter_ok" "$flutter_teste_ruim" "$deno_ok" "$dart_ok" "$sql_ok"

# 1. Testes verdes: o marcador do "build" nasce.
rm -f "$tmp/build-feito"
LOG="$tmp/log-ok" RELEASE_GATE_SKIP_CI=1 \
  RELEASE_GATE_FLUTTER="$flutter_ok" RELEASE_GATE_DENO="$deno_ok" \
  RELEASE_GATE_DART="$dart_ok" RELEASE_GATE_SQL="$sql_ok" \
  bash "$gate"
touch "$tmp/build-feito"
test -f "$tmp/build-feito"
grep -q 'flutter analyze' "$tmp/log-ok"
grep -q 'flutter test' "$tmp/log-ok"
grep -q 'deno test --allow-read supabase/functions' "$tmp/log-ok"
grep -q 'sql' "$tmp/log-ok"
test "$(grep -c 'flutter test' "$tmp/log-ok")" -ge 3

# 2. Teste vermelho: o gate falha e o "build" não roda.
rm -f "$tmp/build-feito"
if LOG="$tmp/log-ruim" RELEASE_GATE_SKIP_CI=1 \
  RELEASE_GATE_FLUTTER="$flutter_teste_ruim" RELEASE_GATE_DENO="$deno_ok" \
  RELEASE_GATE_DART="$dart_ok" RELEASE_GATE_SQL="$sql_ok" \
  bash "$gate"; then
  echo "o gate aceitou teste vermelho" >&2
  exit 1
fi
if [ -f "$tmp/build-feito" ]; then
  echo "o build rodou depois de teste vermelho" >&2
  exit 1
fi
grep -q 'flutter analyze' "$tmp/log-ruim"
grep -q 'flutter test' "$tmp/log-ruim"
if grep -q 'deno test' "$tmp/log-ruim"; then
  echo "deno rodou depois de flutter test falhar" >&2
  exit 1
fi
if grep -q 'sql' "$tmp/log-ruim"; then
  echo "SQL rodou depois de flutter test falhar" >&2
  exit 1
fi

echo "release_quality_gate ok"
