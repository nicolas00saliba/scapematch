#!/usr/bin/env bash
# Tira assinaturas do .app arquivado sem codesign. O exportArchive
# precisa reassinar o app e cada framework, inclusive o Sentry.
# uso: tool/ios_strip_codesign.sh <Runner.app>
set -euo pipefail

app="${1:-}"
if [ -z "$app" ] || [ ! -d "$app" ]; then
  echo "uso: $0 <Runner.app>" >&2
  exit 1
fi

# Primeiro os binários, depois as pastas _CodeSignature.
while IFS= read -r -d '' arquivo; do
  if file "$arquivo" | grep -q 'Mach-O'; then
    codesign --remove-signature "$arquivo" >/dev/null 2>&1 || true
  fi
done < <(find "$app" -type f -print0)

find "$app" -name '_CodeSignature' -type d -prune -exec rm -rf {} +
find "$app" -name 'CodeResources' -type f -delete

echo "Assinaturas removidas de $(basename "$app")."
