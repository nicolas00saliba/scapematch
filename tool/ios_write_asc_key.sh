#!/usr/bin/env bash
# Grava o .p8 da App Store Connect em RUNNER_TEMP. Não imprime o conteúdo.
# uso: tool/ios_write_asc_key.sh <destino>
set -euo pipefail

destino="${1:-}"
if [ -z "$destino" ]; then
  echo "uso: $0 <destino>" >&2
  exit 1
fi
if [ -z "${ASC_KEY_P8:-}" ]; then
  echo "::error::ASC_KEY_P8 ausente."
  exit 1
fi

umask 077
python3 - "$destino" <<'PY'
import os, pathlib, sys

destino = pathlib.Path(sys.argv[1])
bruto = os.environ.get("ASC_KEY_P8", "")
texto = bruto.replace("\r\n", "\n").replace("\\n", "\n").strip() + "\n"
if "BEGIN PRIVATE KEY" not in texto:
    raise SystemExit("ASC_KEY_P8 não parece um arquivo .p8.")
destino.write_text(texto, encoding="utf-8")
destino.chmod(0o600)
PY
