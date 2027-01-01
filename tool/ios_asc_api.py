#!/usr/bin/env python3
"""App Store Connect API: JWT, próximo número de build e espera do TestFlight.

Lê ASC_KEY_ID, ASC_ISSUER_ID e o .p8 em ASC_KEY_PATH. Não imprime a chave,
o JWT nem o conteúdo dos segredos. Sem dependência além da stdlib e do openssl.
"""

from __future__ import annotations

import argparse
import base64
import json
import os
import pathlib
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

API = "https://api.appstoreconnect.apple.com"
BUNDLE_ID = "br.com.escapematch.app"
APPLE_APP_ID = "6853685000"
HTTP_TRANSITORIOS = {408, 429, 500, 502, 503, 504}
TENTATIVAS_HTTP = 6


def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def der_ecdsa_para_jose(der: bytes) -> bytes:
    if len(der) < 8 or der[0] != 0x30:
        raise ValueError("assinatura ECDSA em formato inesperado")
    indice = 2
    if der[1] & 0x80:
        indice = 2 + (der[1] & 0x7F)
    if der[indice] != 0x02:
        raise ValueError("assinatura ECDSA sem inteiro R")
    tamanho_r = der[indice + 1]
    r = der[indice + 2 : indice + 2 + tamanho_r]
    indice = indice + 2 + tamanho_r
    if der[indice] != 0x02:
        raise ValueError("assinatura ECDSA sem inteiro S")
    tamanho_s = der[indice + 1]
    s = der[indice + 2 : indice + 2 + tamanho_s]
    return r.lstrip(b"\x00").rjust(32, b"\x00") + s.lstrip(b"\x00").rjust(32, b"\x00")


def exigir_credenciais() -> tuple[str, str, str]:
    key_id = os.environ.get("ASC_KEY_ID", "").strip()
    issuer = os.environ.get("ASC_ISSUER_ID", "").strip()
    key_path = os.environ.get("ASC_KEY_PATH", "").strip()
    if not key_id or not issuer or not key_path:
        raise SystemExit("ASC_KEY_ID, ASC_ISSUER_ID e ASC_KEY_PATH são obrigatórios.")
    if not pathlib.Path(key_path).is_file():
        raise SystemExit("ASC_KEY_PATH não aponta para o arquivo da chave.")
    return key_id, issuer, key_path


def jwt_atual() -> str:
    key_id, issuer, key_path = exigir_credenciais()
    agora = int(time.time())
    header = b64url(json.dumps({"alg": "ES256", "kid": key_id, "typ": "JWT"}, separators=(",", ":")).encode())
    payload = b64url(
        json.dumps(
            {
                "iss": issuer,
                "iat": agora,
                "exp": agora + 19 * 60,
                "aud": "appstoreconnect-v1",
            },
            separators=(",", ":"),
        ).encode()
    )
    mensagem = f"{header}.{payload}".encode()
    assinado = subprocess.run(
        ["openssl", "dgst", "-sha256", "-sign", key_path],
        input=mensagem,
        check=True,
        capture_output=True,
    )
    return f"{header}.{payload}.{b64url(der_ecdsa_para_jose(assinado.stdout))}"


def espera_retry(tentativa: int) -> float:
    return float(min(2 ** tentativa, 60))


def api_get_url(url: str, rotulo: str) -> dict:
    ultimo_erro = ""
    for tentativa in range(TENTATIVAS_HTTP):
        pedido = urllib.request.Request(
            url,
            headers={
                "Authorization": f"Bearer {jwt_atual()}",
                "Accept": "application/json",
            },
        )
        try:
            with urllib.request.urlopen(pedido, timeout=60) as resposta:
                return json.loads(resposta.read().decode())
        except urllib.error.HTTPError as erro:
            detalhe = erro.read().decode("utf-8", "replace")[:500]
            ultimo_erro = f"App Store Connect HTTP {erro.code} em {rotulo}: {detalhe}"
            if erro.code in HTTP_TRANSITORIOS and tentativa < TENTATIVAS_HTTP - 1:
                time.sleep(espera_retry(tentativa))
                continue
            raise SystemExit(ultimo_erro) from erro
        except (urllib.error.URLError, TimeoutError, json.JSONDecodeError) as erro:
            ultimo_erro = f"App Store Connect indisponível em {rotulo}: {erro}"
            if tentativa < TENTATIVAS_HTTP - 1:
                time.sleep(espera_retry(tentativa))
                continue
            raise SystemExit(ultimo_erro) from erro
    raise SystemExit(ultimo_erro or f"App Store Connect falhou em {rotulo}.")


def api_get(caminho: str, query: dict[str, str] | None = None) -> dict:
    url = API + caminho
    if query:
        url += "?" + urllib.parse.urlencode(query)
    return api_get_url(url, caminho)


def api_get_paginas(caminho: str, query: dict[str, str] | None = None) -> list[dict]:
    dados: list[dict] = []
    pagina = api_get(caminho, query)
    while True:
        dados.extend(pagina.get("data") or [])
        proxima = (pagina.get("links") or {}).get("next")
        if not proxima:
            return dados
        pagina = api_get_url(proxima, "paginação")


def confirmar_app() -> None:
    corpo = api_get(f"/v1/apps/{APPLE_APP_ID}")
    attrs = (corpo.get("data") or {}).get("attributes") or {}
    bundle = attrs.get("bundleId")
    if bundle != BUNDLE_ID:
        raise SystemExit(
            f"O Apple ID {APPLE_APP_ID} não é o bundle {BUNDLE_ID}."
        )
    print(f"App Store Connect: {attrs.get('name') or 'EscapeMatch'} ({BUNDLE_ID}).")


def inteiro_build(valor: str | None) -> int | None:
    if not valor:
        return None
    try:
        return int(str(valor).split(".")[0])
    except ValueError:
        return None


def maior_build_remoto() -> int:
    maior = 0
    for item in api_get_paginas(
        "/v1/builds",
        {
            "filter[app]": APPLE_APP_ID,
            "limit": "200",
            "fields[builds]": "version,processingState",
        },
    ):
        numero = inteiro_build((item.get("attributes") or {}).get("version"))
        if numero is not None and numero > maior:
            maior = numero
    return maior


def versao_pubspec(caminho: pathlib.Path) -> tuple[str, int]:
    for linha in caminho.read_text(encoding="utf-8").splitlines():
        if linha.startswith("version:"):
            bruto = linha.split(":", 1)[1].strip().strip("'\"")
            if "+" in bruto:
                nome, build = bruto.split("+", 1)
                return nome, int(build)
            return bruto, 1
    raise SystemExit("pubspec.yaml sem version.")


def proximo_build(run_number: int, remoto: int, pubspec_build: int) -> int:
    return max(remoto + 1, run_number, pubspec_build, 1)


def build_pedido(valor: str | None, remoto: int) -> int | None:
    """Número pedido no disparo manual, ou None quando o campo veio vazio.

    O pedido só vale se for um inteiro maior que o último build no App Store
    Connect. Caso contrário o build para, em vez de escolher outro número.
    """
    texto = (valor or "").strip()
    if not texto:
        return None
    if not texto.isdigit():
        raise SystemExit(f"build_number inválido: {texto!r}. Use um número inteiro.")
    pedido = int(texto)
    if pedido <= remoto:
        raise SystemExit(
            f"build_number {pedido} não é maior que o último build no App Store Connect ({remoto})."
        )
    return pedido


def cmd_proximo_build(args: argparse.Namespace) -> int:
    confirmar_app()
    nome, pubspec_build = versao_pubspec(pathlib.Path(args.pubspec))
    remoto = maior_build_remoto()
    pedido = build_pedido(getattr(args, "build_number", ""), remoto)
    if pedido is None:
        escolhido = proximo_build(args.run_number, remoto, pubspec_build)
    else:
        escolhido = pedido
        print(f"Build {escolhido} pedido no disparo manual.")
    print(f"Último CFBundleVersion no App Store Connect: {remoto}.")
    print(f"Versão de marketing {nome}, build {escolhido}.")
    pathlib.Path(args.saida).write_text(
        f"MARKETING_VERSION={nome}\nBUILD_NUMBER={escolhido}\n",
        encoding="utf-8",
    )
    return 0


def cmd_esperar(args: argparse.Namespace) -> int:
    confirmar_app()
    prazo = time.time() + args.timeout
    ultimo = ""
    while time.time() < prazo:
        itens = api_get_paginas(
            "/v1/builds",
            {
                "filter[app]": APPLE_APP_ID,
                "filter[version]": str(args.build),
                "limit": "10",
                "fields[builds]": "version,processingState,expired",
            },
        )
        if itens:
            estado = (itens[0].get("attributes") or {}).get("processingState") or ""
            if estado != ultimo:
                print(f"TestFlight build {args.build}: {estado}.")
                ultimo = estado
            if estado == "VALID":
                print(f"Build {args.build} processado e visível no TestFlight.")
                return 0
            if estado in {"FAILED", "INVALID"}:
                raise SystemExit(f"A Apple recusou o processamento do build {args.build}: {estado}.")
        else:
            if ultimo != "AUSENTE":
                print(f"TestFlight ainda não listou o build {args.build}.")
                ultimo = "AUSENTE"
        time.sleep(args.intervalo)
    raise SystemExit(
        f"O build {args.build} não ficou VALID no TestFlight em {args.timeout}s."
    )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="cmd", required=True)

    proximo = sub.add_parser("proximo-build")
    proximo.add_argument("--run-number", type=int, required=True)
    proximo.add_argument("--pubspec", default="pubspec.yaml")
    proximo.add_argument("--build-number", default="")
    proximo.add_argument("--saida", required=True)
    proximo.set_defaults(func=cmd_proximo_build)

    esperar = sub.add_parser("esperar-testflight")
    esperar.add_argument("--build", required=True)
    esperar.add_argument("--timeout", type=int, default=2400)
    esperar.add_argument("--intervalo", type=int, default=30)
    esperar.set_defaults(func=cmd_esperar)

    args = parser.parse_args()
    return args.func(args)


if __name__ == "__main__":
    raise SystemExit(main())
