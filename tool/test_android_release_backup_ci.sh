#!/usr/bin/env bash
# O CI confere o manifesto de release sem montar APK assinado.
# env -u CI não pode aparecer junto de comando que gera pacote.
set -euo pipefail

raiz="$(cd "$(dirname "$0")/.." && pwd)"
yml="$raiz/.github/workflows/ci.yml"

grep -F -q 'flutter build apk --config-only --dart-define=APP_MODE=real' "$yml"
grep -F -q './gradlew :app:processReleaseMainManifest' "$yml"
grep -F -q 'env -u CI -u GITHUB_ACTIONS' "$yml"
grep -F -q 'bash tool/check_android_release_backup.sh' "$yml"

if grep -F -q 'flutter build apk --release' "$yml"; then
  echo "o CI ainda monta APK de release e pediria a keystore" >&2
  exit 1
fi

# A trava de assinatura do release continua no Gradle.
grep -F -q 'Build de release no CI exige a keystore de release' \
  "$raiz/android/app/build.gradle.kts"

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

echo "ci do manifesto de release ok"
