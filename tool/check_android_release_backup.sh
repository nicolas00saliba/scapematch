#!/usr/bin/env bash
# Confere o manifesto final de release: backup desligado.
# uso: bash tool/check_android_release_backup.sh [caminho-do-manifesto]
set -euo pipefail

raiz="$(cd "$(dirname "$0")/.." && pwd)"
manifesto="${1:-}"

python3 - "$raiz" "$manifesto" <<'PY'
import pathlib, sys, xml.etree.ElementTree as ET

raiz = pathlib.Path(sys.argv[1])
informado = sys.argv[2]
android = "{http://schemas.android.com/apk/res/android}"

def exigir_fonte():
    fonte = raiz / "android/app/src/main/AndroidManifest.xml"
    texto = fonte.read_text()
    for trecho in (
        'android:allowBackup="false"',
        'android:fullBackupContent="@xml/backup_rules"',
        'android:dataExtractionRules="@xml/data_extraction_rules"',
    ):
        if trecho not in texto:
            raise SystemExit(f"manifesto fonte sem {trecho}")
    backup = (raiz / "android/app/src/main/res/xml/backup_rules.xml").read_text()
    extracao = (raiz / "android/app/src/main/res/xml/data_extraction_rules.xml").read_text()
    if "<full-backup-content>" not in backup or 'domain="sharedpref"' not in backup:
        raise SystemExit("backup_rules.xml incompleto")
    if "<cloud-backup>" not in extracao or "<device-transfer>" not in extracao:
        raise SystemExit("data_extraction_rules.xml incompleto")

def achar_manifesto():
    if informado:
        caminho = pathlib.Path(informado)
        if not caminho.is_file():
            raise SystemExit(f"manifesto informado não existe: {caminho}")
        return caminho
    candidatos = [
        raiz / "build/app/intermediates/merged_manifest/release/processReleaseMainManifest/AndroidManifest.xml",
        raiz / "build/app/intermediates/merged_manifests/release/processReleaseManifest/AndroidManifest.xml",
        raiz / "build/app/intermediates/packaged_manifests/release/processReleaseManifestForPackage/AndroidManifest.xml",
    ]
    for caminho in candidatos:
        if caminho.is_file():
            return caminho
    extras = list((raiz / "build/app/intermediates").rglob("AndroidManifest.xml")) if (raiz / "build/app/intermediates").is_dir() else []
    release = [p for p in extras if "release" in str(p).lower() and "merged" in str(p).lower()]
    if release:
        return sorted(release, key=lambda p: p.stat().st_mtime, reverse=True)[0]
    return None

exigir_fonte()
caminho = achar_manifesto()
if caminho is None:
    raise SystemExit(
        "manifesto final de release não encontrado. "
        "Gere com ./gradlew :app:processReleaseMainManifest ou flutter build apk --release."
    )

arvore = ET.parse(caminho)
app = arvore.getroot().find("application")
if app is None:
    raise SystemExit(f"{caminho} sem <application>")

allow = app.get(f"{android}allowBackup")
if allow != "false":
    raise SystemExit(f"manifesto final de release com allowBackup={allow!r}, esperado false")

full = app.get(f"{android}fullBackupContent")
extract = app.get(f"{android}dataExtractionRules")
if not full:
    raise SystemExit("manifesto final de release sem fullBackupContent")
if not extract:
    raise SystemExit("manifesto final de release sem dataExtractionRules")

print(f"manifesto final de release ok: {caminho}")
print("allowBackup=false, fullBackupContent e dataExtractionRules presentes")
PY
