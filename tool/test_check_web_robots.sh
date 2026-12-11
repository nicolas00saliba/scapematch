#!/usr/bin/env bash
# A checagem passa nos quatro apps e recusa shell sem noindex,
# link escondido, _headers e robots.txt com Disallow.
set -euo pipefail

raiz=$(cd "$(dirname "$0")/.." && pwd)
check="$raiz/tool/check_web_robots.sh"

bash "$check"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

pagina() {
  cat > "$tmp/index.html" <<EOF
<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="utf-8">
  $1
</head>
<body>
  $2
</body>
</html>
EOF
}

recusa() {
  if bash "$check" "$tmp/index.html"; then
    echo "a checagem aceitou: $1" >&2
    exit 1
  fi
}

pagina '<meta name="robots" content="noindex, nofollow">' \
  '<p><a href="https://escapematch.com.br/">Site oficial do EscapeMatch</a></p>'
bash "$check" "$tmp/index.html"

pagina '' \
  '<p><a href="https://escapematch.com.br/">Site oficial do EscapeMatch</a></p>'
recusa "sem meta robots"

pagina '<meta name="robots" content="noindex">' \
  '<p><a href="https://escapematch.com.br/">Site oficial do EscapeMatch</a></p>'
recusa "noindex sem nofollow"

pagina '<meta name="robots" content="noindex, nofollow">' \
  '<p><a href="https://escapematch.com.br.evil/">Site oficial do EscapeMatch</a></p>'
recusa "host parecido"

pagina '<meta name="robots" content="noindex, nofollow">' \
  '<p style="display:none"><a href="https://escapematch.com.br/">Site oficial do EscapeMatch</a></p>'
recusa "link escondido"

pagina '<meta name="robots" content="noindex, nofollow">' \
  '<noscript><a href="https://escapematch.com.br/">Site oficial do EscapeMatch</a></noscript>'
recusa "link só no noscript"

pagina '<!-- <meta name="robots" content="noindex, nofollow"> -->' \
  '<p><a href="https://escapematch.com.br/">Site oficial do EscapeMatch</a></p>'
recusa "meta só em comentário"

printf 'User-agent: *\n# Disallow: /\nDisallow:\nAllow: /\n' > "$tmp/robots.txt"
pagina '<meta name="robots" content="noindex, nofollow">' \
  '<p><a href="https://escapematch.com.br/">Site oficial do EscapeMatch</a></p>'
bash "$check" "$tmp/index.html"

printf 'User-agent: *\nDisallow: /\n' > "$tmp/robots.txt"
recusa "robots.txt com Disallow"
rm "$tmp/robots.txt"

printf '/\n  X-Robots-Tag: noindex, nofollow\n' > "$tmp/_headers"
recusa "_headers ignorado pelo Pages"
rm "$tmp/_headers"

pagina '<meta name="robots" content="noindex, nofollow">' \
  '<p><a href="https://escapematch.com.br/">Site oficial do EscapeMatch</a></p>
   <script src="flutter_bootstrap.js"></script>'
recusa "link solto no app"

pagina '<meta name="robots" content="noindex, nofollow">' \
  '<div id="scape-splash"><a href="https://escapematch.com.br/">Site oficial do EscapeMatch</a></div>
   <p><a href="https://escapematch.com.br/">Outro</a></p>
   <script>
     window.addEventListener("flutter-first-frame", function () {
       var splash = document.getElementById("scape-splash");
       if (splash) splash.remove();
     });
   </script>
   <script src="flutter_bootstrap.js"></script>'
recusa "link extra fora da abertura"

pagina '<meta name="robots" content="noindex, nofollow">' \
  '<div id="scape-splash"><a href="https://escapematch.com.br/">Site oficial do EscapeMatch</a></div>
   <script src="flutter_bootstrap.js"></script>'
recusa "abertura sem flutter-first-frame"

pagina '<meta name="robots" content="noindex, nofollow">' \
  '<div id="scape-splash"><a href="https://escapematch.com.br/">Site oficial do EscapeMatch</a></div>
   <script>
     window.addEventListener("flutter-first-frame", function () {
       var splash = document.getElementById("scape-splash");
       if (splash) splash.remove();
     });
   </script>
   <script src="flutter_bootstrap.js"></script>'
bash "$check" "$tmp/index.html"

pagina '<meta name="robots" content="noindex, nofollow">' \
  '<div id="scape-splash"><a class="sr-only" href="https://escapematch.com.br/">Site oficial do EscapeMatch</a></div>
   <script>
     window.addEventListener("flutter-first-frame", function () {
       var splash = document.getElementById("scape-splash");
       if (splash) splash.remove();
     });
   </script>
   <script src="flutter_bootstrap.js"></script>'
bash "$check" "$tmp/index.html"

python3 - "$raiz" <<'PY'
import json, pathlib, sys
raiz = pathlib.Path(sys.argv[1])
shells = (
    raiz / "web/index.html",
    raiz / "apps/parceiro/web/index.html",
    raiz / "apps/admin/web/index.html",
)
for path in shells:
    text = path.read_text()
    if 'class="sr-only" href="https://escapematch.com.br/"' not in text:
        raise SystemExit(f"{path}: o link da abertura voltou a ficar visível")
    if "Site oficial do EscapeMatch" not in text:
        raise SystemExit(f"{path}: sumiu o texto do link oficial")

player = (raiz / "web/index.html").read_text()
partner = (raiz / "apps/parceiro/web/index.html").read_text()
admin = (raiz / "apps/admin/web/index.html").read_text()
if "scape-splash-column" not in player or "scape-splash-column" not in partner:
    raise SystemExit("a abertura do jogador ou do Parceiro perdeu o logo")
if "scape-splash-keep" not in player or "scape-splash-keep" not in partner:
    raise SystemExit("sem o aviso da splash, a cortina cobre a rota por 2s")
if 'src="icons/logo.svg"' not in admin:
    raise SystemExit("a abertura do admin perdeu o logo")

def manifesto(path):
    return json.loads(path.read_text())

# O fundo do manifesto é a cor da splash. O jogador abre no branco da
# cortina; o petróleo fica no theme_color, que pinta a barra de status.
player_m = manifesto(raiz / "web/manifest.json")
partner_m = manifesto(raiz / "apps/parceiro/web/manifest.json")
admin_m = manifesto(raiz / "apps/admin/web/manifest.json")
if player_m["background_color"] != "#FFFFFF" or "background: #FFFFFF" not in player:
    raise SystemExit("a splash do jogador deixou de ser branca")
if player_m["theme_color"] != "#0F4C4A" or 'content="#0F4C4A"' not in player:
    raise SystemExit("o theme_color do jogador mudou")
if partner_m["background_color"] != "#111111" or partner_m["theme_color"] != "#111111":
    raise SystemExit("o manifesto do Parceiro não está no preto da splash")
if "background: #111111" not in partner or 'content="#111111"' not in partner:
    raise SystemExit("a splash do Parceiro deixou de ser #111111")
if admin_m["background_color"] != "#000000" or "background: #000000" not in admin:
    raise SystemExit("a splash do admin deixou de ser preta")
print("abertura e manifesto ok")
PY

echo "checagem de noindex ok"
