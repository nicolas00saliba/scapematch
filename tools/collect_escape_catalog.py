#!/usr/bin/env python3
"""Coleta o catálogo público de casas de escape no Brasil.

Fontes:
- Escapers BR (https://www.escapersbr.com/para-jogar/...), páginas públicas.
  O site não publica robots.txt (o caminho devolve a própria página). Só
  baixamos as listas /para-jogar, com pausa entre pedidos.
- Escape Navigator (https://br.escapenavigator.com), se o robots.txt
  permitir a listagem de cidades.

Não entra:
- Google Maps. O robots.txt de www.google.com e maps.google.com barra
  coleta automática. Os links de mapa publicados pelo Escapers BR ficam
  só como referência da página, sem abrir o Google.
- Casa, CEP, CNPJ, telefone ou preço inventados. O que a página não
  mostra fica vazio.

Saída:
- tools/catalog/venue_catalog.csv
- tools/catalog/coleta_relatorio.json
- supabase/migrations/20261211180100_venue_catalog_rows.sql
"""

from __future__ import annotations

import csv
import html as html_lib
import json
import re
import time
import unicodedata
import urllib.error
import urllib.request
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import quote, urlparse

ROOT = Path(__file__).resolve().parents[1]
OUT_DIR = ROOT / "tools" / "catalog"
CSV_PATH = OUT_DIR / "venue_catalog.csv"
REPORT_PATH = OUT_DIR / "coleta_relatorio.json"
SQL_PATH = (
    ROOT / "supabase" / "migrations" / "20261211180100_venue_catalog_rows.sql"
)
CACHE = Path("/tmp/scapematch-catalog-cache")
UA = "ScapeMatchCatalogBot/1.0 (public directory; contact: catalogo@escapematch.app)"
PAUSE = 0.35

STATES = {
    "amazonas": ("AM", "Amazonas"),
    "bahia": ("BA", "Bahia"),
    "distrito-federal": ("DF", "Distrito Federal"),
    "espírito-santo": ("ES", "Espírito Santo"),
    "goias": ("GO", "Goiás"),
    "mato-grosso": ("MT", "Mato Grosso"),
    "mato-grosso-do-sul": ("MS", "Mato Grosso do Sul"),
    "minas-gerais": ("MG", "Minas Gerais"),
    "para": ("PA", "Pará"),
    "paraná": ("PR", "Paraná"),
    "pernambuco": ("PE", "Pernambuco"),
    "rio-de-janeiro": ("RJ", "Rio de Janeiro"),
    "rio-grande-do-norte": ("RN", "Rio Grande do Norte"),
    "rio-grande-do-sul": ("RS", "Rio Grande do Sul"),
    "roraima": ("RR", "Roraima"),
    "santa-catarina": ("SC", "Santa Catarina"),
    "são-paulo": ("SP", "São Paulo"),
}

SKIP_STATE = {"estrangeiras", "virtuais-a-steam"}


def fold(value: str) -> str:
    text = unicodedata.normalize("NFKD", value or "")
    text = "".join(ch for ch in text if not unicodedata.combining(ch))
    return text.casefold()


def normalize_name(value: str) -> str:
    text = fold(value)
    text = re.sub(r"[^a-z0-9]+", " ", text)
    text = re.sub(
        r"\b(escape rooms|escape room|escape game|sala de escape|casa de escape)\b",
        " ",
        text,
    )
    text = re.sub(
        r"\b(ltda|limitada|eireli|epp|me|sa|sociedade|anonima|escape|room|rooms|game|games)\b",
        " ",
        text,
    )
    return re.sub(r"\s+", " ", text).strip()


def normalize_city(value: str) -> str:
    text = fold(value)
    text = re.sub(r"[^a-z0-9]+", " ", text)
    return re.sub(r"\s+", " ", text).strip()


def _parsed(url: str):
    raw = (url or "").strip()
    if not raw:
        return None
    if "://" not in raw:
        raw = "https://" + raw
    return urlparse(raw)


def _host(url: str) -> str:
    parsed = _parsed(url)
    if parsed is None:
        return ""
    host = (parsed.hostname or "").casefold().rstrip(".")
    if host.startswith("www."):
        host = host[4:]
    return host


def _host_is(url: str, name: str) -> bool:
    host = _host(url)
    return host == name or host.endswith("." + name)


def is_map_url(url: str) -> bool:
    if _host_is(url, "goo.gl") or _host_is(url, "maps.app.goo.gl"):
        return True
    if _host_is(url, "google.com") or _host_is(url, "google.com.br"):
        parsed = _parsed(url)
        path = (parsed.path if parsed else "").casefold()
        return path == "/maps" or path.startswith("/maps/")
    return False


def website_key(url: str) -> str:
    if not url or is_map_url(url):
        return ""
    host = _host(url)
    path = re.sub(r"/+$", "", urlparse(url if "://" in url else f"https://{url}").path or "")
    if host in {"", "instagram.com", "wa.me", "api.whatsapp.com"}:
        return ""
    return f"{host}{path}".casefold()


def instagram_key(url: str) -> str:
    if not url:
        return ""
    match = re.search(r"instagram\.com/([A-Za-z0-9._]+)", url, re.I)
    if not match:
        return ""
    handle = match.group(1).casefold().strip(".")
    if handle in {"escapers_br", "p", "reel", "stories"}:
        return ""
    return handle


class _TextExtractor(HTMLParser):
    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self.parts: list[str] = []
        self._skip = 0

    def handle_starttag(self, tag, attrs):
        if tag in {"script", "style"}:
            self._skip += 1

    def handle_endtag(self, tag):
        if tag in {"script", "style"} and self._skip:
            self._skip -= 1
        if tag in {"p", "li", "h1", "h2", "h3", "br", "div"}:
            self.parts.append("\n")

    def handle_data(self, data):
        if self._skip:
            return
        self.parts.append(data)


def visible_text(fragment: str) -> str:
    parser = _TextExtractor()
    parser.feed(fragment)
    lines = []
    for raw in "".join(parser.parts).splitlines():
        line = re.sub(r"\s+", " ", raw).strip()
        if line:
            lines.append(line)
    return "\n".join(lines)


def fetch(url: str) -> str:
    CACHE.mkdir(parents=True, exist_ok=True)
    key = re.sub(r"[^a-z0-9]+", "-", url.casefold())[:180]
    path = CACHE / f"{key}.html"
    if path.exists() and path.stat().st_size > 0:
        return path.read_text(encoding="utf-8", errors="replace")
    request = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(request, timeout=45) as response:
        body = response.read().decode("utf-8", "replace")
    path.write_text(body, encoding="utf-8")
    time.sleep(PAUSE)
    return body


def site_url(path: str) -> str:
    return "https://www.escapersbr.com" + quote(path, safe="/")


def robots_allows(origin: str, path: str) -> tuple[bool, str]:
    try:
        body = fetch(f"{origin}/robots.txt")
    except urllib.error.HTTPError as error:
        return True, f"robots.txt HTTP {error.code}"
    except Exception as error:  # noqa: BLE001
        return True, f"robots.txt indisponível ({error.__class__.__name__})"
    if "<html" in body[:500].casefold() or "escapers" in body[:800].casefold():
        return True, "sem robots.txt (a URL devolve a página do site)"
    agent = "*"
    disallows: list[str] = []
    applies = False
    for line in body.splitlines():
        stripped = line.split("#", 1)[0].strip()
        if not stripped or ":" not in stripped:
            continue
        key, value = [part.strip() for part in stripped.split(":", 1)]
        if key.casefold() == "user-agent":
            applies = value == "*" or "scapematch" in value.casefold()
            if value == "*":
                agent = "*"
        elif applies and key.casefold() == "disallow" and value:
            disallows.append(value)
    for rule in disallows:
        if rule == "/":
            return False, f"robots bloqueia {rule} para {agent}"
        if path.startswith(rule):
            return False, f"robots bloqueia {rule}"
    return True, "robots permite a listagem"


def parse_city_page(html: str, city: str, uf: str, page_url: str) -> list[dict]:
    houses: list[dict] = []
    chunks = re.split(r"<h3\b", html, flags=re.I)
    for chunk in chunks[1:]:
        name_match = re.search(
            r"<span[^>]*>(.*?)</span>", chunk, flags=re.I | re.S
        )
        if not name_match:
            continue
        name = html_lib.unescape(re.sub(r"<[^>]+>", "", name_match.group(1)))
        name = re.sub(r"\s+", " ", name).strip(" >")
        if len(name) < 2 or normalize_city(name) == normalize_city(city):
            continue
        if name.casefold() in {"voltar", "mais"}:
            continue
        links = re.findall(r'href="([^"]+)"', chunk, flags=re.I)
        website = ""
        instagram = ""
        maps = ""
        for href in links:
            href = href.replace("&amp;", "&")
            if _host_is(href, "instagram.com") or _host_is(href, "escapersbr.com"):
                if _host_is(href, "instagram.com") and not instagram:
                    parsed = _parsed(href)
                    handle = (parsed.path if parsed else "").strip("/").split("/")[0]
                    if handle and handle.casefold() != "escapers_br":
                        instagram = f"https://www.instagram.com/{handle}/"
                continue
            if is_map_url(href):
                if not maps:
                    maps = href
                continue
            if _host_is(href, "wa.me") or _host_is(href, "whatsapp.com") or href.startswith("mailto:"):
                continue
            if href.startswith("http") and not website:
                website = href.split("?")[0]
        text = visible_text(chunk)
        address = ""
        for line in text.splitlines():
            if line == name or line.startswith("Site"):
                continue
            if re.search(r"\(\d+\s*min\)", line, re.I):
                continue
            if re.search(r"\b(rua|r\.|av\.|avenida|rodovia|alameda|travessa|praça|praca|estrada)\b", fold(line)):
                address = line
                break
            if re.search(r"\d", line) and "," in line and len(line) < 120:
                address = line
        houses.append(
            {
                "name": name[:120],
                "city_name": city,
                "state_code": uf,
                "address": address[:180],
                "website": website[:300],
                "instagram": instagram[:200],
                "maps_url": maps[:300],
                "source": "escapersbr",
                "source_url": page_url,
            }
        )
    return houses


def city_links(state_slug: str, html: str) -> list[tuple[str, str]]:
    found: list[tuple[str, str]] = []
    prefix = f"/para-jogar/{state_slug}/"
    for href, label in re.findall(
        r'href="([^"]+)"[^>]*>(.*?)</a>', html, flags=re.I | re.S
    ):
        path = href.split("?")[0]
        if not path.startswith(prefix):
            continue
        rest = path[len(prefix) :].strip("/")
        if not rest or "/" in rest:
            continue
        name = re.sub(r"<[^>]+>", "", label)
        name = re.sub(r"\s+", " ", name).strip()
        name = re.sub(r"\s*\(\d+[^)]*\)\s*$", "", name).strip()
        if len(name) < 2:
            name = rest.replace("-", " ").title()
        found.append((path, name))
    # A home do estado às vezes não repete o texto do link. Pega o path cru.
    if not found:
        for path in sorted(set(re.findall(rf"/para-jogar/{re.escape(state_slug)}/[a-z0-9à-ú-]+", html, flags=re.I))):
            rest = path.split("/")[-1]
            found.append((path, rest.replace("-", " ").title()))
    unique = []
    seen = set()
    for path, name in found:
        if path in seen:
            continue
        seen.add(path)
        unique.append((path, name))
    return unique


def collect_escapers() -> tuple[list[dict], dict]:
    allowed, note = robots_allows("https://www.escapersbr.com", "/para-jogar/")
    stats = {
        "source": "escapersbr",
        "robots": note,
        "allowed": allowed,
        "states": 0,
        "cities": 0,
        "rows": 0,
        "errors": [],
    }
    if not allowed:
        return [], stats
    rows: list[dict] = []
    for slug, (uf, _state_name) in STATES.items():
        if slug in SKIP_STATE:
            continue
        page = site_url(f"/para-jogar/{slug}")
        try:
            html = fetch(page)
        except Exception as error:  # noqa: BLE001
            stats["errors"].append(f"{slug}: {error}")
            continue
        stats["states"] += 1
        for path, city in city_links(slug, html):
            url = site_url(path)
            try:
                city_html = fetch(url)
            except Exception as error:  # noqa: BLE001
                stats["errors"].append(f"{path}: {error}")
                continue
            parsed = parse_city_page(city_html, city, uf, url)
            rows.extend(parsed)
            stats["cities"] += 1
    stats["rows"] = len(rows)
    return rows, stats


def collect_navigator() -> tuple[list[dict], dict]:
    origin = "https://br.escapenavigator.com"
    allowed, note = robots_allows(origin, "/escape-rooms")
    stats = {
        "source": "escapenavigator",
        "robots": note,
        "allowed": allowed,
        "rows": 0,
        "errors": [],
    }
    if not allowed:
        return [], stats
    try:
        html = fetch(f"{origin}/escape-rooms")
    except Exception as error:  # noqa: BLE001
        stats["errors"].append(str(error))
        return [], stats
    # A página pública lista cidades. Cada cidade tem o nome da casa no
    # HTML estático quando o diretório não depende só de JavaScript.
    rows: list[dict] = []
    city_paths = sorted(
        set(re.findall(r'href="(/pt/city/[^"]+|/escape-rooms/[^"]+)"', html))
    )
    if not city_paths:
        # Sem lista de casas no HTML estático: não inventamos a partir do
        # nome da cidade.
        stats["errors"].append("HTML estático sem ficha de casa")
        return [], stats
    for path in city_paths[:80]:
        url = origin + path
        try:
            page = fetch(url)
        except Exception as error:  # noqa: BLE001
            stats["errors"].append(f"{path}: {error}")
            continue
        # Ficha: título da casa e cidade visíveis. Sem endereço inventado.
        title = re.search(r"<title>([^<]+)</title>", page, re.I)
        if not title:
            continue
        heading = re.sub(r"\s+", " ", title.group(1)).strip()
        if "escape" not in fold(heading) and "sala" not in fold(heading):
            continue
        rows.append(
            {
                "name": heading[:120],
                "city_name": "",
                "state_code": "",
                "address": "",
                "website": "",
                "instagram": "",
                "maps_url": "",
                "source": "escapenavigator",
                "source_url": url,
            }
        )
    # Descarta linha sem cidade: não dá para deduplicar nem para o índice.
    rows = [row for row in rows if row["city_name"] and row["state_code"]]
    stats["rows"] = len(rows)
    return rows, stats


class UnionFind:
    def __init__(self, size: int) -> None:
        self.parent = list(range(size))

    def find(self, item: int) -> int:
        while self.parent[item] != item:
            self.parent[item] = self.parent[self.parent[item]]
            item = self.parent[item]
        return item

    def union(self, left: int, right: int) -> None:
        a, b = self.find(left), self.find(right)
        if a != b:
            self.parent[b] = a


def display_city(name: str) -> str:
    text = re.sub(r"\s+", " ", name).strip()
    if not text:
        return text
    lowered = text.casefold()
    if lowered == text or text.isupper():
        small = {"de", "da", "do", "das", "dos", "e"}
        parts = []
        for index, word in enumerate(text.split(" ")):
            token = word.casefold()
            if index and token in small:
                parts.append(token)
            else:
                parts.append(token[:1].upper() + token[1:] if token else token)
        return " ".join(parts)
    return text


def similar_name(left: str, right: str) -> bool:
    if not left or not right:
        return False
    if left == right or left in right or right in left:
        return True
    a = {left[i : i + 3] for i in range(max(len(left) - 2, 0))}
    b = {right[i : i + 3] for i in range(max(len(right) - 2, 0))}
    if not a or not b:
        return False
    return len(a & b) / len(a | b) >= 0.72


def dedupe(rows: list[dict]) -> tuple[list[dict], int]:
    usable = []
    for row in rows:
        row["name_normalized"] = normalize_name(row["name"])
        row["city_normalized"] = normalize_city(row["city_name"])
        row["website_key"] = website_key(row.get("website", ""))
        row["instagram_key"] = instagram_key(row.get("instagram", ""))
        if not row["name_normalized"] or not row["city_normalized"] or not row["state_code"]:
            continue
        usable.append(row)
    finder = UnionFind(len(usable))
    buckets: dict[tuple, int] = {}

    def absorb(key: tuple, index: int) -> None:
        if not key[-1]:
            return
        previous = buckets.get(key)
        if previous is None:
            buckets[key] = index
        else:
            finder.union(previous, index)

    for index, row in enumerate(usable):
        place = (row["state_code"], row["city_normalized"])
        absorb((*place, "name", row["name_normalized"]), index)
        # Site ou Instagram só junta grafia parecida na mesma cidade.
        # Unidade com outro nome (Escape 60 Moema e Vila Olímpia) fica.
        for previous, other in enumerate(usable[:index]):
            if other["state_code"] != row["state_code"]:
                continue
            if other["city_normalized"] != row["city_normalized"]:
                continue
            same_site = (
                row["website_key"]
                and row["website_key"] == other["website_key"]
            ) or (
                row["instagram_key"]
                and row["instagram_key"] == other["instagram_key"]
            )
            if same_site and similar_name(row["name_normalized"], other["name_normalized"]):
                finder.union(previous, index)
    groups: dict[int, list[dict]] = {}
    for index, row in enumerate(usable):
        groups.setdefault(finder.find(index), []).append(row)
    merged = [merge_group(group) for group in groups.values()]
    merged.sort(key=lambda row: (row["state_code"], row["city_normalized"], row["name_normalized"]))
    removed = len(usable) - len(merged)
    return merged, removed


def merge_group(group: list[dict]) -> dict:
    def richest(field: str) -> str:
        values = [row.get(field, "") for row in group if row.get(field)]
        if not values:
            return ""
        return max(values, key=len)

    sources = []
    urls = []
    for row in group:
        if row["source"] not in sources:
            sources.append(row["source"])
        if row["source_url"] not in urls:
            urls.append(row["source_url"])
    base = max(group, key=lambda row: len(row.get("address", "")) + len(row.get("website", "")))
    base = dict(base)
    base["address"] = richest("address") or base.get("address", "")
    base["website"] = richest("website") or base.get("website", "")
    base["instagram"] = richest("instagram") or base.get("instagram", "")
    base["maps_url"] = richest("maps_url")
    base["source"] = "+".join(sources)
    base["source_url"] = urls[0]
    base["city_name"] = display_city(base["city_name"])
    base["city_normalized"] = normalize_city(base["city_name"])
    base["source_urls"] = " | ".join(urls)
    if is_map_url(base.get("website", "")):
        base["maps_url"] = base["maps_url"] or base["website"]
        base["website"] = ""
    base["website_key"] = website_key(base["website"])
    base["instagram_key"] = instagram_key(base["instagram"])
    return base


def sql_literal(value: str) -> str:
    return "'" + value.replace("'", "''") + "'"


def write_sql(rows: list[dict]) -> None:
    lines = [
        "-- Gerado por tools/collect_escape_catalog.py. Não edite à mão.",
        "-- Idempotente: a chave é nome normalizado + cidade + UF.",
        "insert into public.venue_catalog (",
        "  name, city_name, state_code, address, website, instagram,",
        "  source, source_url, name_normalized, city_normalized,",
        "  website_key, instagram_key",
        ") values",
    ]
    values = []
    for row in rows:
        values.append(
            "("
            + ", ".join(
                [
                    sql_literal(row["name"]),
                    sql_literal(row["city_name"]),
                    sql_literal(row["state_code"]),
                    sql_literal(row.get("address", "")),
                    sql_literal(row.get("website", "")),
                    sql_literal(row.get("instagram", "")),
                    sql_literal(row["source"]),
                    sql_literal(row["source_url"]),
                    sql_literal(row["name_normalized"]),
                    sql_literal(row["city_normalized"]),
                    sql_literal(row.get("website_key", "")),
                    sql_literal(row.get("instagram_key", "")),
                ]
            )
            + ")"
        )
    lines.append(",\n".join(values))
    lines.append(
        """
on conflict (name_normalized, state_code, city_normalized) do update
set
  address = case
    when char_length(excluded.address) > char_length(public.venue_catalog.address)
      then excluded.address
    else public.venue_catalog.address
  end,
  website = coalesce(nullif(public.venue_catalog.website, ''), excluded.website),
  instagram = coalesce(nullif(public.venue_catalog.instagram, ''), excluded.instagram),
  website_key = coalesce(nullif(public.venue_catalog.website_key, ''), nullif(excluded.website_key, '')),
  instagram_key = coalesce(nullif(public.venue_catalog.instagram_key, ''), nullif(excluded.instagram_key, '')),
  source = excluded.source,
  source_url = excluded.source_url;

update public.venue_catalog as catalog
set city_id = city.id
from public.cities as city
where catalog.city_id is null
  and city.state_code = catalog.state_code
  and lower(extensions.unaccent('extensions.unaccent'::regdictionary, city.name))
    = lower(extensions.unaccent('extensions.unaccent'::regdictionary, catalog.city_name));
"""
    )
    SQL_PATH.write_text("\n".join(lines) + "\n", encoding="utf-8")


def write_csv(rows: list[dict]) -> None:
    fields = [
        "name",
        "city_name",
        "state_code",
        "address",
        "website",
        "instagram",
        "source",
        "source_url",
        "maps_url",
        "name_normalized",
        "city_normalized",
    ]
    with CSV_PATH.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=fields, extrasaction="ignore")
        writer.writeheader()
        writer.writerows(rows)


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    google_maps, google_note = robots_allows("https://www.google.com", "/maps")
    maps_host, maps_note = robots_allows("https://maps.google.com", "/maps")
    escapers_rows, escapers_stats = collect_escapers()
    navigator_rows, navigator_stats = collect_navigator()
    raw = escapers_rows + navigator_rows
    merged, removed = dedupe(raw)
    write_csv(merged)
    write_sql(merged)
    by_source: dict[str, int] = {}
    by_uf: dict[str, int] = {}
    missing_address = 0
    missing_site = 0
    for row in merged:
        by_source[row["source"]] = by_source.get(row["source"], 0) + 1
        by_uf[row["state_code"]] = by_uf.get(row["state_code"], 0) + 1
        if not row.get("address"):
            missing_address += 1
        if not row.get("website") and not row.get("instagram"):
            missing_site += 1
    report = {
        "raw_rows": len(raw),
        "catalog_rows": len(merged),
        "duplicates_removed": removed,
        "by_source": by_source,
        "by_uf": dict(sorted(by_uf.items())),
        "without_address": missing_address,
        "without_website_and_instagram": missing_site,
        "google_maps": {
            "collected": False,
            "reason": (
                "Não coletamos o Google Maps. robots.txt barra /search e /local, "
                "que são a listagem. O endereço vem da página do Escapers BR. "
                f"Leitura de www.google.com: {google_note}. maps.google.com: {maps_note}."
            ),
        },
        "escapersbr": escapers_stats,
        "escapenavigator": navigator_stats,
        "not_invented": [
            "CEP",
            "CNPJ",
            "telefone",
            "renda mensal",
            "preço",
        ],
    }
    REPORT_PATH.write_text(
        json.dumps(report, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(json.dumps(report, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
