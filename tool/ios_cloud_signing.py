#!/usr/bin/env python3
"""ExportOptions de App Store com assinatura automática na nuvem.

Não lê certificado, perfil nem senha. O time entra só no plist temporário.
"""

from __future__ import annotations

import pathlib
import plistlib
import sys


def main() -> int:
    if len(sys.argv) != 3:
        print("uso: ios_cloud_signing.py <team> <export.plist>", file=sys.stderr)
        return 1
    team, export_path = sys.argv[1:3]
    if not team:
        print("time vazio", file=sys.stderr)
        return 1
    pathlib.Path("ios/Flutter/Release.xcconfig").write_text(
        '#include "Generated.xcconfig"\n'
        f"DEVELOPMENT_TEAM={team}\n"
        "CODE_SIGN_STYLE=Automatic\n",
        encoding="utf-8",
    )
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
