#!/usr/bin/env bash
# Confere se o IPA de loja está assinado com Apple Distribution,
# inclusive frameworks embutidos. Não imprime certificado nem perfil.
# uso: tool/ios_verify_ipa.sh <arquivo.ipa>
set -euo pipefail

ipa="${1:-}"
if [ -z "$ipa" ] || [ ! -f "$ipa" ]; then
  echo "uso: $0 <arquivo.ipa>" >&2
  exit 1
fi

tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT
unzip -q "$ipa" -d "$tmpdir"
app=""
for candidato in "$tmpdir/Payload/"*.app; do
  if [ -d "$candidato" ]; then
    app="$candidato"
    break
  fi
done
if [ -z "$app" ]; then
  echo "::error::O IPA não tem Payload/*.app."
  exit 1
fi

falhou=0
verificar() {
  local alvo="$1"
  local info
  if ! codesign --verify --strict "$alvo" >/dev/null 2>&1; then
    echo "::error::Sem assinatura válida: ${alvo#"$tmpdir"/}"
    falhou=1
    return
  fi
  info="$(codesign -dv --verbose=2 "$alvo" 2>&1 || true)"
  if ! printf '%s\n' "$info" | grep -q 'Authority=Apple Distribution'; then
    echo "::error::Assinatura que não é Apple Distribution: ${alvo#"$tmpdir"/}"
    falhou=1
  fi
}

verificar "$app"
while IFS= read -r -d '' framework; do
  verificar "$framework"
done < <(find "$app/Frameworks" \( -name '*.framework' -o -name '*.dylib' \) -print0 2>/dev/null)

if [ ! -f "$app/embedded.mobileprovision" ]; then
  echo "::error::O IPA não tem embedded.mobileprovision."
  falhou=1
fi

if [ "$falhou" != "0" ]; then
  exit 1
fi
echo "IPA assinado com Apple Distribution, frameworks inclusive."
