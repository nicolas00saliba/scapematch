#!/usr/bin/env bash
# O CI confere o manifesto de release sem montar APK assinado.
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

echo "ci do manifesto de release ok"
