#!/usr/bin/env python3
"""Prepara assinatura manual do IPA a partir do perfil já importado.

Lê time, nome do perfil e identidade pelos argumentos. Não imprime esses
valores. Não grava certificado nem senha.
"""

from __future__ import annotations

import pathlib
import plistlib
import sys


def main() -> int:
    if len(sys.argv) != 5:
        print(
            "uso: ios_manual_signing.py <team> <perfil> <identidade> <export.plist>",
            file=sys.stderr,
        )
        return 1
    team, profile, identity, export_path = sys.argv[1:5]
    pathlib.Path("ios/Flutter/Release.xcconfig").write_text(
        '#include "Generated.xcconfig"\n'
        f"DEVELOPMENT_TEAM={team}\n"
        "CODE_SIGN_STYLE=Manual\n"
        f"CODE_SIGN_IDENTITY={identity}\n"
        f"PROVISIONING_PROFILE_SPECIFIER={profile}\n",
        encoding="utf-8",
    )
    pbx = pathlib.Path("ios/Runner.xcodeproj/project.pbxproj")
    text = pbx.read_text(encoding="utf-8")
    needle = '"CODE_SIGN_IDENTITY[sdk=iphoneos*]" = "iPhone Developer";'
    if needle not in text:
        print("project.pbxproj não tem a identidade iPhone Developer esperada.", file=sys.stderr)
        return 1
    pbx.write_text(
        text.replace(needle, f'"CODE_SIGN_IDENTITY[sdk=iphoneos*]" = "{identity}";'),
        encoding="utf-8",
    )
    with open(export_path, "wb") as handle:
        plistlib.dump(
            {
                "method": "app-store",
                "teamID": team,
                "signingStyle": "manual",
                "signingCertificate": identity,
                "provisioningProfiles": {
                    "br.com.escapematch.app": profile,
                },
            },
            handle,
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
