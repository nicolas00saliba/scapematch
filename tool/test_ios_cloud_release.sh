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
if grep -F -q -- '--upload-package' "$raiz/tool/ios_upload_testflight.sh"; then
  echo "o fallback --upload-package sem apple-id não deve existir" >&2
  exit 1
fi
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
if "NSLocationAlwaysAndWhenInUseUsageDescription" not in info:
    raise SystemExit("falta NSLocationAlwaysAndWhenInUseUsageDescription")
if "NSPhotoLibraryUsageDescription" not in info:
    raise SystemExit("falta NSPhotoLibraryUsageDescription")
if info.get("UIBackgroundModes"):
    raise SystemExit("não habilitar localização em segundo plano")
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
assert mod.build_pedido("", 4) is None
assert mod.build_pedido(None, 4) is None
assert mod.build_pedido("5", 4) == 5
for pedido, remoto in (("4", 4), ("3", 4), ("abc", 4), ("5.1", 4), ("-6", 4)):
    try:
        mod.build_pedido(pedido, remoto)
    except SystemExit:
        pass
    else:
        raise AssertionError(f"build_pedido aceitou {pedido!r} com remoto {remoto}")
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
assert jose != b"\x00" * 64
pub = tmpdir / "test.pub"
subprocess.run(["openssl","pkey","-in",str(key),"-pubout","-out",str(pub)], check=True)
sig = tmpdir / "sig.der"
sig.write_bytes(der)
msg = tmpdir / "msg.bin"
msg.write_bytes(mensagem)
ver = subprocess.run(
    ["openssl","dgst","-sha256","-verify",str(pub),"-signature",str(sig), str(msg)],
    capture_output=True,
    text=True,
)
assert ver.returncode == 0, ver.stderr
assert mod.espera_retry(0) == 1
assert mod.espera_retry(3) == 8
assert 500 in mod.HTTP_TRANSITORIOS
assert 503 in mod.HTTP_TRANSITORIOS
PY

# ExportOptions da nuvem, sem alterar o repositório de verdade.
cp "$raiz/ios/Flutter/Release.xcconfig" "$tmpdir/Release.xcconfig.bak"
# Simula o include dos Pods que o flutter build pode gravar.
printf '%s\n' '#include "Generated.xcconfig"' '#include? "Pods/Target Support Files/Pods-Runner/Pods-Runner.release.xcconfig"' 'DEVELOPMENT_TEAM=OLDTEAM' > "$raiz/ios/Flutter/Release.xcconfig"
python3 "$raiz/tool/ios_cloud_signing.py" "V7CYWW7ZXM" "$tmpdir/export.plist"
python3 - "$tmpdir/export.plist" "$raiz/ios/Flutter/Release.xcconfig" <<'PY'
import pathlib, plistlib, sys
with open(sys.argv[1], "rb") as handle:
    opcoes = plistlib.load(handle)
assert opcoes["method"] == "app-store-connect"
assert opcoes["signingStyle"] == "automatic"
assert opcoes["teamID"] == "V7CYWW7ZXM"
texto = pathlib.Path(sys.argv[2]).read_text()
assert '#include "Generated.xcconfig"' in texto
assert '#include? "Pods/Target Support Files/Pods-Runner/Pods-Runner.release.xcconfig"' in texto
assert "DEVELOPMENT_TEAM=V7CYWW7ZXM" in texto
assert "DEVELOPMENT_TEAM=OLDTEAM" not in texto
assert "CODE_SIGN_STYLE=Automatic" in texto
PY
cp "$tmpdir/Release.xcconfig.bak" "$raiz/ios/Flutter/Release.xcconfig"

python3 - "$yml" <<'PY'
import sys, yaml
wf = yaml.safe_load(open(sys.argv[1]))
on = wf.get("on", wf.get(True))
inputs = on["workflow_dispatch"]["inputs"]
assert inputs["enviar_testflight"]["type"] == "boolean"
assert inputs["enviar_testflight"]["default"] is False
assert inputs["build_number"]["required"] is False
passos = {p["name"]: p for p in wf["jobs"]["ios"]["steps"]}
for nome in ("Upload IPA to TestFlight", "Wait for TestFlight processing"):
    cond = passos[nome]["if"]
    assert "inputs.enviar_testflight == true" in cond, (nome, cond)
PY

echo "ios cloud release ok"
