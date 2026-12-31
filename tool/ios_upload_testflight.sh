#!/usr/bin/env bash
# Envia o IPA ao App Store Connect / TestFlight com a chave da API.
# Não imprime a chave. O .p8 precisa estar em ASC_KEY_PATH.
# uso: tool/ios_upload_testflight.sh <ipa>
set -euo pipefail

ipa="${1:-}"
if [ -z "$ipa" ] || [ ! -f "$ipa" ]; then
  echo "::error::IPA ausente para o upload ao TestFlight."
  exit 1
fi
if [ -z "${ASC_KEY_ID:-}" ] || [ -z "${ASC_ISSUER_ID:-}" ] || [ -z "${ASC_KEY_PATH:-}" ]; then
  echo "::error::Credenciais da App Store Connect ausentes no upload."
  exit 1
fi
if [ ! -f "${ASC_KEY_PATH}" ]; then
  echo "::error::ASC_KEY_PATH não aponta para o .p8."
  exit 1
fi

chave_dir="${HOME}/.appstoreconnect/private_keys"
mkdir -p "${chave_dir}"
chmod 700 "${HOME}/.appstoreconnect" "${chave_dir}"
# altool procura AuthKey_<id>.p8 nesse diretório.
cp "${ASC_KEY_PATH}" "${chave_dir}/AuthKey_${ASC_KEY_ID}.p8"
chmod 600 "${chave_dir}/AuthKey_${ASC_KEY_ID}.p8"

limpar_chave_altool() {
  rm -f "${chave_dir}/AuthKey_${ASC_KEY_ID}.p8"
}
trap limpar_chave_altool EXIT

log_upload="$(mktemp)"
trap 'rm -f "${log_upload}"; limpar_chave_altool' EXIT

if xcrun altool --upload-app --type ios --file "${ipa}" \
  --apiKey "${ASC_KEY_ID}" --apiIssuer "${ASC_ISSUER_ID}" >"${log_upload}" 2>&1; then
  cat "${log_upload}"
  if grep -E -q 'ITMS-90683|Missing Purpose String' "${log_upload}"; then
    echo "::error::A Apple aceitou o upload, mas avisou purpose string ausente."
    exit 1
  fi
  echo "Upload ao App Store Connect concluído."
  exit 0
fi
cat "${log_upload}"

echo "::error::O upload do IPA ao App Store Connect falhou."
exit 1
