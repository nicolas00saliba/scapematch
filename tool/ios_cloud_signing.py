#!/usr/bin/env python3
"""ExportOptions de App Store com assinatura automática na nuvem.

Não lê certificado, perfil nem senha. O time entra só no plist temporário.
"""

from __future__ import annotations

import pathlib
import plistlib
import sys


def atualizar_xcconfig(caminho: pathlib.Path, team: str) -> None:
    """Mantém includes e o resto do arquivo; só grava time e estilo."""
    if caminho.is_file():
        linhas = caminho.read_text(encoding="utf-8").splitlines()
    else:
        linhas = ['#include "Generated.xcconfig"']
    novas: list[str] = []
    viu_team = False
    viu_estilo = False
    for linha in linhas:
        chave = linha.split("=", 1)[0].strip()
        if chave == "DEVELOPMENT_TEAM":
            novas.append(f"DEVELOPMENT_TEAM={team}")
            viu_team = True
        elif chave == "CODE_SIGN_STYLE":
            novas.append("CODE_SIGN_STYLE=Automatic")
            viu_estilo = True
        else:
            novas.append(linha)
    if not viu_team:
        novas.append(f"DEVELOPMENT_TEAM={team}")
    if not viu_estilo:
        novas.append("CODE_SIGN_STYLE=Automatic")
    caminho.write_text("\n".join(novas) + "\n", encoding="utf-8")


def main() -> int:
    if len(sys.argv) != 3:
        print("uso: ios_cloud_signing.py <team> <export.plist>", file=sys.stderr)
        return 1
    team, export_path = sys.argv[1:3]
    if not team:
        print("time vazio", file=sys.stderr)
        return 1
    atualizar_xcconfig(pathlib.Path("ios/Flutter/Release.xcconfig"), team)
    with open(export_path, "wb") as handle:
        plistlib.dump(
            {
                "method": "app-store-connect",
                "teamID": team,
                "signingStyle": "automatic",
                "destination": "export",
                "uploadSymbols": True,
            },
            handle,
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
