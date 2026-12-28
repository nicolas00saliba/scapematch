#!/usr/bin/env bash
# env -u CI não pode aparecer junto de comando que gera pacote.
set -euo pipefail

raiz="$(cd "$(dirname "$0")/.." && pwd)"

python3 - "$raiz" <<'PY'
import pathlib, sys

raiz = pathlib.Path(sys.argv[1])
alvos = [
    raiz / ".github/workflows/android-aab.yml",
    raiz / ".github/workflows/android-apk.yml",
    raiz / ".github/workflows/ios-release.yml",
    raiz / ".github/workflows/ci.yml",
]
proibido = (
    "assemble",
    "bundle",
    "appbundle",
    "flutter build apk",
    "flutter build ipa",
    "flutter build ios",
)

for caminho in alvos:
    if not caminho.is_file():
        continue
    for numero, linha in enumerate(caminho.read_text().splitlines(), start=1):
        if "env -u CI" not in linha and "env -u GITHUB_ACTIONS" not in linha:
            continue
        baixo = linha.lower()
        if any(trecho in baixo for trecho in proibido):
            raise SystemExit(
                f"{caminho}:{numero} tira CI de um comando que gera pacote"
            )

print("env -u CI fora dos comandos de pacote")
PY
