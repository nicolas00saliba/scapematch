#!/usr/bin/env bash
# Consulta ao GitHub: falha, cancelamento, andamento e erro bloqueiam.
set -euo pipefail

raiz="$(cd "$(dirname "$0")/.." && pwd)"
gate="$raiz/tool/release_quality_gate.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

flutter_ok="$tmp/flutter-ok"
deno_ok="$tmp/deno-ok"
dart_ok="$tmp/dart-ok"
sql_ok="$tmp/sql-ok"
gh_falso="$tmp/gh-falso"
cat > "$flutter_ok" <<'SH'
#!/usr/bin/env bash
echo "flutter $*" >> "$LOG"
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
cat > "$gh_falso" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
workflow=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --workflow) workflow="$2"; shift 2 ;;
    *) shift ;;
  esac
done
if [ "${GH_FALHA:-}" = "1" ]; then
  echo "consulta falhou" >&2
  exit 1
fi
arquivo="$GH_DIR/$workflow.json"
if [ ! -f "$arquivo" ]; then
  echo '[]'
  exit 0
fi
cat "$arquivo"
SH
chmod +x "$flutter_ok" "$deno_ok" "$dart_ok" "$sql_ok" "$gh_falso"

rodar() {
  LOG="$tmp/log" \
    GITHUB_SHA=abc123 \
    GITHUB_REPOSITORY=exemplo/repo \
    GH_TOKEN=token \
    GH_DIR="$tmp/runs" \
    RELEASE_GATE_GH="$gh_falso" \
    RELEASE_GATE_FLUTTER="$flutter_ok" \
    RELEASE_GATE_DENO="$deno_ok" \
    RELEASE_GATE_DART="$dart_ok" \
    RELEASE_GATE_SQL="$sql_ok" \
    bash "$gate"
}

gravar() {
  mkdir -p "$tmp/runs"
  printf '%s\n' "$2" > "$tmp/runs/$1.json"
}

sucesso='[{"headSha":"abc123","status":"completed","conclusion":"success","createdAt":"2026-12-28T12:00:00Z"}]'
falha='[{"headSha":"abc123","status":"completed","conclusion":"failure","createdAt":"2026-12-28T13:00:00Z"}]'
cancelado='[{"headSha":"abc123","status":"completed","conclusion":"cancelled","createdAt":"2026-12-28T13:00:00Z"}]'
andamento='[
  {"headSha":"abc123","status":"in_progress","conclusion":null,"createdAt":"2026-12-28T14:00:00Z"},
  {"headSha":"abc123","status":"completed","conclusion":"success","createdAt":"2026-12-28T12:00:00Z"}
]'

# 1. As duas execuções mais recentes verdes liberam sem repetir a suíte.
: > "$tmp/log"
gravar ci.yml "$sucesso"
gravar edge-functions.yml "$sucesso"
rodar
test ! -s "$tmp/log"

# 2. CI vermelho bloqueia e não cai na suíte local.
: > "$tmp/log"
gravar ci.yml "$falha"
gravar edge-functions.yml "$sucesso"
if rodar; then
  echo "CI vermelho liberou o pacote" >&2
  exit 1
fi
test ! -s "$tmp/log"

# 3. Cancelado também bloqueia.
gravar ci.yml "$cancelado"
if rodar; then
  echo "CI cancelado liberou o pacote" >&2
  exit 1
fi

# 4. Execução mais recente em andamento não usa o sucesso antigo.
gravar ci.yml "$andamento"
if rodar; then
  echo "CI em andamento liberou o pacote" >&2
  exit 1
fi

# 5. Edge functions vermelhas bloqueiam.
gravar ci.yml "$sucesso"
gravar edge-functions.yml "$falha"
if rodar; then
  echo "Edge functions vermelhas liberaram o pacote" >&2
  exit 1
fi

# 6. Sem execução, a suíte completa roda, inclusive SQL.
: > "$tmp/log"
rm -rf "$tmp/runs"
mkdir -p "$tmp/runs"
rodar
grep -q 'flutter test' "$tmp/log"
grep -q 'sql' "$tmp/log"
grep -q 'deno test --allow-read supabase/functions' "$tmp/log"

# 7. Erro ao consultar o GitHub não libera e não pula para a suíte.
: > "$tmp/log"
if GH_FALHA=1 rodar; then
  echo "erro de consulta liberou o pacote" >&2
  exit 1
fi
test ! -s "$tmp/log"

echo "release_quality_gate_ci ok"
