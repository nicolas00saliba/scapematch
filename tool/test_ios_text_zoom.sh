#!/usr/bin/env bash
# O jogador, o Parceiro e o Admin levam o mesmo guard de zoom do iOS.
# O site não deixa input, textarea ou select abaixo de 16px.
# A prova no WebKit roda quando o pacote playwright está instalado.
set -euo pipefail

raiz=$(cd "$(dirname "$0")/.." && pwd)

python3 - "$raiz" <<'PY'
import pathlib, re, sys
raiz = pathlib.Path(sys.argv[1])
files = [
    raiz / "web/index.html",
    raiz / "apps/parceiro/web/index.html",
    raiz / "apps/admin/web/index.html",
]
blocks = []
for path in files:
    text = path.read_text()
    found = re.findall(
        r"<!-- scape-ios-zoom:start -->.*?<!-- scape-ios-zoom:end -->",
        text,
        re.S,
    )
    if len(found) != 1:
        raise SystemExit(f"{path} tem {len(found)} blocos de zoom")
    block = found[0]
    for needle in (
        "html.scape-ios input",
        "font-size: 16px !important",
        "touch-action",
        "maximum-scale=1",
        "function lockViewport(content)",
        "visualViewport",
        "attachShadow",
        "/iP(hone|ad|od)/",
        "MacIntel",
        "initial-scale=1",
    ):
        if needle not in block:
            raise SystemExit(f"{path.name} sem {needle}")
    blocks.append(block)
if len(set(blocks)) != 1:
    raise SystemExit("o guard de zoom divergiu entre os index.html")

def lock_viewport(content):
    locked = re.sub(r"initial-scale\s*=\s*[^,]+", "initial-scale=1", content, flags=re.I)
    locked = re.sub(r"maximum-scale\s*=\s*[^,]+", "maximum-scale=1", locked, flags=re.I)
    if not re.search(r"maximum-scale\s*=", locked, re.I):
        locked += ", maximum-scale=1"
    if not re.search(r"initial-scale\s*=", locked, re.I):
        locked += ", initial-scale=1"
    return locked

flutter = "width=device-width, initial-scale=1.0, maximum-scale=5.0, viewport-fit=cover"
locked = lock_viewport(flutter)
if locked != "width=device-width, initial-scale=1, maximum-scale=1, viewport-fit=cover":
    raise SystemExit(f"trava inesperada: {locked}")
bare = lock_viewport("width=device-width, viewport-fit=cover")
if "initial-scale=1" not in bare or "maximum-scale=1" not in bare or "viewport-fit=cover" not in bare:
    raise SystemExit(f"trava sem escalas: {bare}")

css = (raiz / "apps/site/src/styles/global.css").read_text()
rule = "input,\ntextarea,\nselect {\n  font-size: max(16px, 1em);\n}"
if rule not in css:
    raise SystemExit("o site perdeu o piso de 16px")
if "font-size: 1.25rem;" not in css:
    raise SystemExit("o holerite perdeu a fonte de 1.25rem")
print("ok guard de zoom nos três shells e no site")
PY

if command -v node >/dev/null 2>&1 && node -e "require('playwright')" >/dev/null 2>&1; then
  node "$raiz/tool/ios_text_zoom_probe.mjs"
else
  echo "playwright ausente; prova no WebKit pulada"
fi
