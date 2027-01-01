#!/usr/bin/env python3
"""App Store Connect: estado das versões e envio de uma versão à App Review.

Reaproveita o JWT de tool/ios_asc_api.py. Lê ASC_KEY_ID, ASC_ISSUER_ID e
ASC_KEY_PATH. Não imprime a chave nem o JWT.
"""

from __future__ import annotations

import argparse
import importlib.util
import json
import pathlib
import sys
import time
import urllib.error
import urllib.request

RAIZ = pathlib.Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("ios_asc_api", RAIZ / "ios_asc_api.py")
api = importlib.util.module_from_spec(spec)
spec.loader.exec_module(api)

APP = api.APPLE_APP_ID


def chamar(metodo: str, caminho: str, corpo: dict | None = None) -> dict:
    dados = json.dumps(corpo).encode() if corpo is not None else None
    for tentativa in range(api.TENTATIVAS_HTTP):
        pedido = urllib.request.Request(
            api.API + caminho,
            data=dados,
            method=metodo,
            headers={
                "Authorization": f"Bearer {api.jwt_atual()}",
                "Accept": "application/json",
                "Content-Type": "application/json",
            },
        )
        try:
            with urllib.request.urlopen(pedido, timeout=60) as resposta:
                texto = resposta.read().decode()
                return json.loads(texto) if texto.strip() else {}
        except urllib.error.HTTPError as erro:
            detalhe = erro.read().decode("utf-8", "replace")[:1500]
            if erro.code in api.HTTP_TRANSITORIOS and tentativa < api.TENTATIVAS_HTTP - 1:
                time.sleep(api.espera_retry(tentativa))
                continue
            raise SystemExit(f"App Store Connect HTTP {erro.code} em {metodo} {caminho}: {detalhe}") from erro
        except (urllib.error.URLError, TimeoutError) as erro:
            if tentativa < api.TENTATIVAS_HTTP - 1:
                time.sleep(api.espera_retry(tentativa))
                continue
            raise SystemExit(f"App Store Connect indisponível em {metodo} {caminho}: {erro}") from erro
    raise SystemExit(f"App Store Connect falhou em {metodo} {caminho}.")


def versoes() -> list[dict]:
    return api.api_get_paginas(
        f"/v1/apps/{APP}/appStoreVersions",
        {"filter[platform]": "IOS", "limit": "50"},
    )


def builds() -> list[dict]:
    return api.api_get_paginas(
        "/v1/builds",
        {
            "filter[app]": APP,
            "limit": "50",
            "include": "preReleaseVersion",
            "fields[builds]": "version,processingState,expired,uploadedDate,preReleaseVersion",
            "fields[preReleaseVersions]": "version,platform",
        },
    )


def builds_com_trem() -> list[tuple[dict, str]]:
    url = api.API + "/v1/builds?" + "&".join(
        [
            f"filter[app]={APP}",
            "limit=50",
            "include=preReleaseVersion",
            "fields[builds]=version,processingState,expired,uploadedDate,preReleaseVersion",
            "fields[preReleaseVersions]=version,platform",
        ]
    )
    corpo = api.api_get_url(url, "builds")
    trens = {
        item["id"]: (item.get("attributes") or {}).get("version")
        for item in corpo.get("included") or []
    }
    saida = []
    for b in corpo.get("data") or []:
        rel = ((b.get("relationships") or {}).get("preReleaseVersion") or {}).get("data") or {}
        saida.append((b, trens.get(rel.get("id"), "?")))
    return saida


def localizacoes(versao_id: str) -> list[dict]:
    return api.api_get_paginas(f"/v1/appStoreVersions/{versao_id}/appStoreVersionLocalizations", {"limit": "50"})


def submissoes() -> list[dict]:
    return api.api_get_paginas(
        "/v1/reviewSubmissions",
        {"filter[app]": APP, "filter[platform]": "IOS", "limit": "50"},
    )


def estado() -> None:
    api.confirmar_app()
    print("== Versões da App Store (IOS) ==")
    for v in versoes():
        a = v.get("attributes") or {}
        print(
            f"id={v['id']} versao={a.get('versionString')} estado={a.get('appStoreState')} "
            f"estadoAppVersion={a.get('appVersionState')} releaseType={a.get('releaseType')} "
            f"criada={a.get('createdDate')}"
        )
        for loc in localizacoes(v["id"]):
            la = loc.get("attributes") or {}
            desc = la.get("description") or ""
            print(
                f"   loc {la.get('locale')}: whatsNew={la.get('whatsNew')!r} "
                f"descricao_chars={len(desc)} keywords={'sim' if la.get('keywords') else 'nao'} "
                f"supportUrl={la.get('supportUrl')}"
            )
        try:
            b = api.api_get(f"/v1/appStoreVersions/{v['id']}/build")
            bd = b.get("data")
            print(f"   build anexado: {bd.get('id') if bd else None} {(bd or {}).get('attributes', {}).get('version')}")
        except SystemExit as erro:
            print(f"   build anexado: erro {erro}")
    print("== Builds ==")
    for b, trem in builds_com_trem():
        a = b.get("attributes") or {}
        print(
            f"id={b['id']} trem={trem} build={a.get('version')} estado={a.get('processingState')} "
            f"expirado={a.get('expired')} enviado={a.get('uploadedDate')}"
        )
    print("== Submissões de revisão (IOS) ==")
    for s in submissoes():
        a = s.get("attributes") or {}
        print(f"id={s['id']} estado={a.get('state')} enviada={a.get('submittedDate')}")
        try:
            itens = api.api_get_paginas(f"/v1/reviewSubmissions/{s['id']}/items", {"limit": "50"})
            for item in itens:
                print(f"   item {item['id']} estado={(item.get('attributes') or {}).get('state')}")
        except SystemExit as erro:
            print(f"   itens: erro {erro}")


def achar_versao(numero: str) -> dict | None:
    for v in versoes():
        if (v.get("attributes") or {}).get("versionString") == numero:
            return v
    return None


def achar_build(trem: str, numero: str) -> dict | None:
    for b, t in builds_com_trem():
        a = b.get("attributes") or {}
        if t == trem and str(a.get("version")) == numero and not a.get("expired"):
            return b
    return None


def submeter(versao: str, base: str, build: str, novidades: str, locale: str) -> None:
    api.confirmar_app()
    alvo = achar_versao(versao)
    if alvo is None:
        print(f"Criando versão {versao} (IOS), lançamento automático após aprovação.")
        criado = chamar(
            "POST",
            "/v1/appStoreVersions",
            {
                "data": {
                    "type": "appStoreVersions",
                    "attributes": {"platform": "IOS", "versionString": versao, "releaseType": "AFTER_APPROVAL"},
                    "relationships": {"app": {"data": {"type": "apps", "id": APP}}},
                }
            },
        )
        alvo = criado["data"]
        time.sleep(10)
    else:
        a = alvo.get("attributes") or {}
        print(f"Versão {versao} já existe: id={alvo['id']} estado={a.get('appStoreState')}.")
        if a.get("releaseType") != "AFTER_APPROVAL":
            chamar(
                "PATCH",
                f"/v1/appStoreVersions/{alvo['id']}",
                {"data": {"type": "appStoreVersions", "id": alvo["id"], "attributes": {"releaseType": "AFTER_APPROVAL"}}},
            )
            print("releaseType ajustado para AFTER_APPROVAL.")
    vid = alvo["id"]

    locs = localizacoes(vid)
    print("Localizações da versão nova: " + ", ".join((l.get("attributes") or {}).get("locale", "?") for l in locs))
    base_v = achar_versao(base)
    base_locs = {(l.get("attributes") or {}).get("locale"): l for l in localizacoes(base_v["id"])} if base_v else {}
    for loc in locs:
        la = loc.get("attributes") or {}
        loc_nome = la.get("locale")
        mudancas: dict = {}
        if loc_nome == locale and la.get("whatsNew") != novidades:
            mudancas["whatsNew"] = novidades
        anterior = (base_locs.get(loc_nome) or {}).get("attributes") or {}
        for campo in ("description", "keywords", "marketingUrl", "promotionalText", "supportUrl"):
            if not la.get(campo) and anterior.get(campo):
                mudancas[campo] = anterior[campo]
        if mudancas:
            chamar(
                "PATCH",
                f"/v1/appStoreVersionLocalizations/{loc['id']}",
                {"data": {"type": "appStoreVersionLocalizations", "id": loc["id"], "attributes": mudancas}},
            )
            print(f"Localização {loc_nome}: atualizados {sorted(mudancas)}.")

    b = achar_build(versao, build)
    if b is None:
        raise SystemExit(f"Build {build} do trem {versao} não encontrado no App Store Connect.")
    if (b.get("attributes") or {}).get("processingState") != "VALID":
        raise SystemExit(f"Build {build} não está VALID: {(b.get('attributes') or {}).get('processingState')}")
    chamar(
        "PATCH",
        f"/v1/appStoreVersions/{vid}/relationships/build",
        {"data": {"type": "builds", "id": b["id"]}},
    )
    print(f"Build {versao} ({build}) anexado: id={b['id']}.")

    aberta = None
    for s in submissoes():
        if (s.get("attributes") or {}).get("state") == "READY_FOR_REVIEW":
            aberta = s
            break
    if aberta is None:
        criada = chamar(
            "POST",
            "/v1/reviewSubmissions",
            {
                "data": {
                    "type": "reviewSubmissions",
                    "attributes": {"platform": "IOS"},
                    "relationships": {"app": {"data": {"type": "apps", "id": APP}}},
                }
            },
        )
        aberta = criada["data"]
        print(f"Submissão criada: id={aberta['id']}.")
    else:
        print(f"Submissão aberta reaproveitada: id={aberta['id']}.")
    sid = aberta["id"]

    itens = api.api_get_paginas(f"/v1/reviewSubmissions/{sid}/items", {"limit": "50", "include": "appStoreVersion"})
    ja = False
    for item in itens:
        rel = ((item.get("relationships") or {}).get("appStoreVersion") or {}).get("data") or {}
        if rel.get("id") == vid:
            ja = True
    if not ja:
        chamar(
            "POST",
            "/v1/reviewSubmissionItems",
            {
                "data": {
                    "type": "reviewSubmissionItems",
                    "relationships": {
                        "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sid}},
                        "appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}},
                    },
                }
            },
        )
        print("Versão adicionada à submissão.")

    chamar(
        "PATCH",
        f"/v1/reviewSubmissions/{sid}",
        {"data": {"type": "reviewSubmissions", "id": sid, "attributes": {"submitted": True}}},
    )
    print(f"Submissão {sid} enviada à App Review.")
    time.sleep(15)
    estado()


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__)
    sub = p.add_subparsers(dest="cmd", required=True)
    sub.add_parser("estado")
    s = sub.add_parser("submeter")
    s.add_argument("--versao", required=True)
    s.add_argument("--base", required=True)
    s.add_argument("--build", required=True)
    s.add_argument("--novidades", required=True)
    s.add_argument("--locale", default="pt-BR")
    args = p.parse_args()
    if args.cmd == "estado":
        estado()
    else:
        submeter(args.versao, args.base, args.build, args.novidades, args.locale)
    return 0


if __name__ == "__main__":
    sys.exit(main())
