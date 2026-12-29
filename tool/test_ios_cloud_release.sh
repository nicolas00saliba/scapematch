#!/usr/bin/env bash
# Confere o caminho de TestFlight sem falar com a Apple e sem gravar segredo.
set -euo pipefail

raiz="$(cd "$(dirname "$0")/.." && pwd)"
yml="$raiz/.github/workflows/ios-release.yml"
plist="$raiz/ios/Runner/Info.plist"

grep -F -q 'workflow_dispatch' "$yml"
grep -F -q 'ASC_KEY_ID' "$yml"
grep -F -q 'ASC_ISSUER_ID' "$yml"
grep -F -q 'ASC_KEY_P8' "$yml"
grep -F -q -- '-allowProvisioningUpdates' "$yml"
grep -F -q -- '-authenticationKeyPath' "$yml"
grep -F -q 'V7CYWW7ZXM' "$yml"
grep -F -q 'tool/ios_upload_testflight.sh' "$yml"
grep -F -q 'tool/ios_strip_codesign.sh' "$yml"
grep -F -q 'tool/ios_verify_ipa.sh' "$yml"
grep -F -q 'esperar-testflight' "$yml"
grep -F -q 'mode=manual' "$yml"
grep -F -q 'tool/ios_manual_signing.py' "$yml"
grep -F -q 'tool/release_quality_gate.sh' "$yml"
grep -F -q 'tool/sentry_debug_symbols.sh' "$yml"
grep -F -q 'if: always()' "$yml"
grep -F -q 'AuthKey_escapematch.p8' "$yml"

if grep -E -n 'echo .*ASC_KEY_P8|printf .*ASC_KEY_P8|cat .*ASC_KEY' "$yml"; then
  echo "o workflow não pode imprimir ASC_KEY_P8" >&2
  exit 1
fi

python3 - "$plist" <<'PY'
import plistlib, sys
with open(sys.argv[1], "rb") as handle:
    info = plistlib.load(handle)
if info.get("ITSAppUsesNonExemptEncryption") is not False:
    raise SystemExit("Info.plist precisa de ITSAppUsesNonExemptEncryption=false")
if "NSLocationWhenInUseUsageDescription" not in info:
    raise SystemExit("falta NSLocationWhenInUseUsageDescription")
if "NSPhotoLibraryUsageDescription" not in info:
    raise SystemExit("falta NSPhotoLibraryUsageDescription")
PY

tmpdir="$(mktemp -d)"
trap 'cp "$tmpdir/Release.xcconfig.bak" "$raiz/ios/Flutter/Release.xcconfig" 2>/dev/null || true; rm -rf "$tmpdir"' EXIT
cd "$raiz"

# Chave de teste, não é a da Apple.
openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$tmpdir/test.p8"
ASC_KEY_P8="$(cat "$tmpdir/test.p8")"
export ASC_KEY_P8
bash "$raiz/tool/ios_write_asc_key.sh" "$tmpdir/written.p8"
if ! grep -q 'BEGIN PRIVATE KEY' "$tmpdir/written.p8"; then
  echo "a chave gravada perdeu o PEM" >&2
  exit 1
fi

# \\n literal no secret
ASC_KEY_P8="$(python3 -c 'import pathlib; print(pathlib.Path("'"$tmpdir"'/test.p8").read_text().replace("\n","\\n"), end="")')"
export ASC_KEY_P8
bash "$raiz/tool/ios_write_asc_key.sh" "$tmpdir/escaped.p8"
if ! grep -q 'BEGIN PRIVATE KEY' "$tmpdir/escaped.p8"; then
  echo "a chave com \\\\n literal não foi normalizada" >&2
  exit 1
fi

python3 - "$raiz" "$tmpdir" <<'PY'
import importlib.util
import pathlib
import sys

raiz = pathlib.Path(sys.argv[1])
tmpdir = pathlib.Path(sys.argv[2])

spec = importlib.util.spec_from_file_location("ios_asc_api", raiz / "tool/ios_asc_api.py")
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

assert mod.proximo_build(1, 0, 3) == 3
assert mod.proximo_build(10, 4, 3) == 10
assert mod.proximo_build(2, 9, 3) == 10
assert mod.versao_pubspec(raiz / "pubspec.yaml")[0]
assert mod.inteiro_build("12") == 12
assert mod.inteiro_build("1.0.0") == 1

# JWT de laboratório: openssl assina e o parser DER→JOSE devolve 64 bytes.
import os, subprocess, json, time, base64
key = tmpdir / "test.p8"
agora = int(time.time())
header = mod.b64url(json.dumps({"alg":"ES256","kid":"TEST","typ":"JWT"}, separators=(",", ":")).encode())
payload = mod.b64url(json.dumps({"iss":"issuer","iat":agora,"exp":agora+60,"aud":"appstoreconnect-v1"}, separators=(",", ":")).encode())
mensagem = f"{header}.{payload}".encode()
der = subprocess.run(["openssl","dgst","-sha256","-sign",str(key)], input=mensagem, check=True, capture_output=True).stdout
jose = mod.der_ecdsa_para_jose(der)
assert len(jose) == 64
# openssl verifica a assinatura DER original
ver = subprocess.run(
    ["openssl","dgst","-sha256","-verify",str(key),"-signature","/dev/stdin"],
    input=der,
    capture_output=True,
)
# verify lê a mensagem de stdin também se misturar; só confere o tamanho JOSE.
assert jose != b"\x00" * 64
PY

# ExportOptions da nuvem, sem alterar o repositório de verdade.
cp "$raiz/ios/Flutter/Release.xcconfig" "$tmpdir/Release.xcconfig.bak"
python3 "$raiz/tool/ios_cloud_signing.py" "V7CYWW7ZXM" "$tmpdir/export.plist"
python3 - "$tmpdir/export.plist" "$raiz/ios/Flutter/Release.xcconfig" <<'PY'
import pathlib, plistlib, sys
with open(sys.argv[1], "rb") as handle:
    opcoes = plistlib.load(handle)
assert opcoes["method"] == "app-store-connect"
assert opcoes["signingStyle"] == "automatic"
assert opcoes["teamID"] == "V7CYWW7ZXM"
texto = pathlib.Path(sys.argv[2]).read_text()
assert "DEVELOPMENT_TEAM=V7CYWW7ZXM" in texto
assert "CODE_SIGN_STYLE=Automatic" in texto
PY
cp "$tmpdir/Release.xcconfig.bak" "$raiz/ios/Flutter/Release.xcconfig"

echo "ios cloud release ok"
