#!/usr/bin/env python3
"""Gera os rasters do logo novo do Jogador, do site e da landing.

A fonte é assets/brand/logo_simbolo.svg, o pin aprovado em 22/12/2026.
Não redesenha o símbolo: só centraliza, com escala uniforme, no tamanho
de cada arquivo. O Parceiro e o Admin não entram.

    python3 tool/render_player_logo.py

Precisa de Pillow e CairoSVG.
"""

from __future__ import annotations

import io
import math
import struct
from pathlib import Path

import cairosvg
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
# Desenho aprovado. O arquivo do app usa o mesmo traço num viewBox
# um pouco maior, para o contorno branco do tema escuro não cortar.
SYMBOL = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="10 10 180 245.546"><path d="M100 255.546 C149.722 181.814 189.999 149.177 190 100.001 A90 90 0 1 0 10 100.001 C10.001 149.177 50.278 181.814 100 255.546 Z" fill="#0F4C4A"/><circle cx="100" cy="100.77" r="64.39" fill="#FFFFFF"/><circle cx="64" cy="78" r="11" fill="#D2642A"/><path d="M50.0 115.5 L50.0 107.0 A14.0 14.0 0 0 1 78.0 107.0 L78.0 115.5 Z" fill="#D2642A"/><circle cx="136" cy="78" r="11" fill="#D2642A"/><path d="M122.0 115.5 L122.0 107.0 A14.0 14.0 0 0 1 150.0 107.0 L150.0 115.5 Z" fill="#D2642A"/><circle cx="100" cy="66" r="14" fill="#D2642A"/><path d="M81.0 114.6 L81.0 103.0 A19.0 19.0 0 0 1 119.0 103.0 L119.0 114.6 Z" fill="#D2642A"/><g transform="translate(0 0.64)"><circle cx="100" cy="134" r="10" fill="#0F4C4A"/><path d="M94.5 139 L90 158.7 L110 158.7 L105.5 139 Z" fill="#0F4C4A"/></g></svg>"""
COMPLETE = (ROOT / "assets/brand/logo_completo_transparente.svg").read_text()

# viewBox do símbolo aprovado.
VB_X, VB_Y, VB_W, VB_H = 10.0, 10.0, 180.0, 245.546
WHITE = (255, 255, 255, 255)
CREAM = (244, 241, 234, 255)


def render_svg(svg: str, width: int, height: int) -> Image.Image:
    png = cairosvg.svg2png(
        bytestring=svg.encode(),
        output_width=width,
        output_height=height,
    )
    image = Image.open(io.BytesIO(png)).convert("RGBA")
    if image.size != (width, height):
        raise SystemExit(f"render {image.size}, esperado {(width, height)}")
    return image


def pin_image(pixel_height: int) -> Image.Image:
    """Raster do pin na altura pedida, proporção do viewBox, sem esticar."""
    pixel_height = max(1, pixel_height)
    pixel_width = max(1, round(pixel_height * VB_W / VB_H))
    # Rasteriza maior e reduz com Lanczos para o traço não serrilhar.
    scale = 4 if pixel_height < 512 else 2
    big = render_svg(SYMBOL, pixel_width * scale, pixel_height * scale)
    return big.resize((pixel_width, pixel_height), Image.Resampling.LANCZOS)


def paste_center(canvas: Image.Image, pin: Image.Image) -> None:
    x = (canvas.width - pin.width) // 2
    y = (canvas.height - pin.height) // 2
    canvas.alpha_composite(pin, (x, y))


def fit_pin(canvas_w: int, canvas_h: int, max_h_ratio: float) -> Image.Image:
    pin_h = max(1, round(canvas_h * max_h_ratio))
    pin = pin_image(pin_h)
    if pin.width > canvas_w * max_h_ratio:
        pin_h = max(1, round(canvas_w * max_h_ratio * VB_H / VB_W))
        pin = pin_image(pin_h)
    return pin


def square_icon(size: int, background: tuple[int, int, int, int], height_ratio: float) -> Image.Image:
    canvas = Image.new("RGBA", (size, size), background)
    paste_center(canvas, fit_pin(size, size, height_ratio))
    return canvas


def content_radius(image: Image.Image, background_test) -> float:
    width, height = image.size
    cx = (width - 1) / 2
    cy = (height - 1) / 2
    farthest = 0.0
    pixels = image.load()
    for y in range(height):
        for x in range(width):
            if background_test(pixels[x, y]):
                continue
            farthest = max(farthest, math.hypot(x - cx, y - cy))
    return farthest


def fit_inside_circle(size: int, background, safe_radius: float, start_ratio: float) -> Image.Image:
    """Diminui o pin até a silhueta caber no círculo seguro."""
    ratio = start_ratio
    image = square_icon(size, background, ratio)
    for _ in range(12):
        radius = content_radius(
            image,
            lambda px: px[3] < 16 or (px[0] > 250 and px[1] > 250 and px[2] > 250 and background[3] == 255),
        )
        if radius <= safe_radius:
            return image
        ratio *= (safe_radius / radius) * 0.98
        image = square_icon(size, background, ratio)
    raise SystemExit(f"pin não coube no círculo seguro de {size}px")


def save_png(image: Image.Image, path: Path, *, rgb: bool = False) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    out = image.convert("RGB") if rgb else image
    out.save(path, format="PNG")


def save_jpeg(image: Image.Image, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    image.convert("RGB").save(path, format="JPEG", quality=92, optimize=True)


def save_ico(path: Path, sizes: tuple[int, ...], maker) -> None:
    frames = [maker(size) for size in sizes]
    payloads: list[bytes] = []
    for image in frames:
        buffer = io.BytesIO()
        image.save(buffer, format="PNG")
        payloads.append(buffer.getvalue())
    count = len(frames)
    header = struct.pack("<HHH", 0, 1, count)
    entries = bytearray()
    body = bytearray()
    offset = 6 + 16 * count
    for image, blob in zip(frames, payloads):
        width = 0 if image.width >= 256 else image.width
        height = 0 if image.height >= 256 else image.height
        entries += struct.pack("<BBBBHHII", width, height, 0, 0, 1, 32, len(blob), offset)
        body += blob
        offset += len(blob)
    path.write_bytes(header + entries + body)


def write_svg(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text if text.endswith("\n") else text + "\n")


def render_brand() -> None:
    symbol_png = render_svg(SYMBOL, 2048, 2662)
    # O arquivo antigo é 2048×2662. O pin novo é mais estreito: centraliza
    # na mesma tela, sem esticar.
    canvas = Image.new("RGBA", (2048, 2662), (0, 0, 0, 0))
    pin = pin_image(2662)
    paste_center(canvas, pin)
    save_png(canvas, ROOT / "assets/brand/logo_simbolo.png")

    complete = render_svg(COMPLETE, 2400, 720)
    save_png(complete, ROOT / "assets/brand/logo_completo_transparente.png")

    cover = square_icon(1408, WHITE, 0.78)
    save_jpeg(cover, ROOT / "assets/brand/pin_capa.jpg")


def render_web() -> None:
    # Mesma folga dos ícones atuais: o pin ocupa cerca de 78% da altura,
    # e o maskable fica dentro do círculo de 40% do lado.
    save_png(square_icon(64, WHITE, 0.78), ROOT / "web/favicon.png", rgb=True)
    save_png(square_icon(192, WHITE, 0.78), ROOT / "web/icons/Icon-192.png", rgb=True)
    save_png(square_icon(512, WHITE, 0.78), ROOT / "web/icons/Icon-512.png", rgb=True)
    for size in (192, 512):
        icon = fit_inside_circle(size, WHITE, size * 0.40, 0.62)
        save_png(icon, ROOT / f"web/icons/Icon-maskable-{size}.png", rgb=True)


def render_android() -> None:
    launchers = {
        "mdpi": 48,
        "hdpi": 72,
        "xhdpi": 96,
        "xxhdpi": 144,
        "xxxhdpi": 192,
    }
    foregrounds = {
        "mdpi": 108,
        "hdpi": 162,
        "xhdpi": 216,
        "xxhdpi": 324,
        "xxxhdpi": 432,
    }
    # Splash quadrada: no Android 12+ o ícone entra num círculo.
    splashes = {
        "mdpi": 125,
        "hdpi": 188,
        "xhdpi": 250,
        "xxhdpi": 375,
        "xxxhdpi": 500,
    }
    res = ROOT / "android/app/src/main/res"
    for density, size in launchers.items():
        icon = square_icon(size, WHITE, 0.72)
        save_png(icon, res / f"mipmap-{density}/ic_launcher.png")
    for density, size in foregrounds.items():
        # Zona segura do ícone adaptativo: círculo de 66 dp num canvas de 108 dp.
        safe = size * (66 / 108) / 2
        icon = fit_inside_circle(size, (0, 0, 0, 0), safe, 0.58)
        save_png(icon, res / f"mipmap-{density}/ic_launcher_foreground.png")
    for density, size in splashes.items():
        # Círculo da abertura: o pin inteiro fica dentro de ~2/3 do lado.
        icon = fit_inside_circle(size, (0, 0, 0, 0), size * 0.33, 0.62)
        save_png(icon, res / f"drawable-{density}/splash_logo.png")


def render_ios() -> None:
    icons = {
        "Icon-App-20x20@1x.png": 20,
        "Icon-App-20x20@2x.png": 40,
        "Icon-App-20x20@3x.png": 60,
        "Icon-App-29x29@1x.png": 29,
        "Icon-App-29x29@2x.png": 58,
        "Icon-App-29x29@3x.png": 87,
        "Icon-App-40x40@1x.png": 40,
        "Icon-App-40x40@2x.png": 80,
        "Icon-App-40x40@3x.png": 120,
        "Icon-App-60x60@2x.png": 120,
        "Icon-App-60x60@3x.png": 180,
        "Icon-App-76x76@1x.png": 76,
        "Icon-App-76x76@2x.png": 152,
        "Icon-App-83.5x83.5@2x.png": 167,
        "Icon-App-1024x1024@1x.png": 1024,
    }
    folder = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    for name, size in icons.items():
        save_png(square_icon(size, WHITE, 0.72), folder / name, rgb=True)

    launches = {
        "LaunchImage.png": (120, 156),
        "LaunchImage@2x.png": (240, 312),
        "LaunchImage@3x.png": (360, 468),
    }
    launch_dir = ROOT / "ios/Runner/Assets.xcassets/LaunchImage.imageset"
    for name, (width, height) in launches.items():
        canvas = Image.new("RGBA", (width, height), (0, 0, 0, 0))
        paste_center(canvas, fit_pin(width, height, 0.92))
        save_png(canvas, launch_dir / name)


def plate(size: int, background, height_ratio: float) -> Image.Image:
    return square_icon(size, background, height_ratio)


def render_site_and_landing() -> None:
    symbol = SYMBOL if SYMBOL.endswith("\n") else SYMBOL + "\n"
    for path in (
        ROOT / "apps/site/public/assets/logo-simbolo.svg",
        ROOT / "apps/site/public/assets/favicon.svg",
        ROOT / "apps/landing/assets/logo-simbolo.svg",
        ROOT / "apps/landing/assets/favicon.svg",
    ):
        write_svg(path, symbol)

    site = ROOT / "apps/site/public"
    for size in (32, 48, 96, 192, 512):
        save_png(plate(size, CREAM, 0.775), site / f"assets/favicon-{size}.png")
    save_png(plate(512, CREAM, 0.775), site / "assets/logo-512.png")
    touch = plate(180, CREAM, 0.775)
    save_png(touch, site / "apple-touch-icon.png")
    save_png(touch, site / "assets/apple-touch.png")
    save_ico(site / "favicon.ico", (16, 32, 48, 64, 96, 128, 192, 256), lambda size: plate(size, CREAM, 0.775))

    landing = ROOT / "apps/landing/assets"
    save_png(plate(32, CREAM, 0.775), landing / "favicon-32.png")
    save_png(plate(180, CREAM, 0.775), landing / "apple-touch.png")


def replace_og_pin(path: Path) -> None:
    """Troca só o pin da arte de compartilhamento. O letreiro permanece."""
    image = Image.open(path).convert("RGBA")
    # O pin antigo fica à esquerda do letreiro e acima da frase.
    left, top, right, bottom = 147, 171, 266, 356
    cream = image.getpixel((20, 20))
    for y in range(168, 358):
        for x in range(140, 269):
            image.putpixel((x, y), cream)
    # O pin novo é mais estreito na mesma altura, mas a caixa antiga
    # termina antes do E. Cabe na largura antiga para não encostar no letreiro.
    pin_w = right - left
    pin_h = max(1, round(pin_w * VB_H / VB_W))
    pin = pin_image(pin_h)
    x = left + ((right - left) - pin.width) // 2
    y = top + ((bottom - top) - pin.height) // 2
    image.alpha_composite(pin, (x, y))
    image.convert("RGB").save(path, format="PNG")


def main() -> None:
    render_brand()
    render_web()
    render_android()
    render_ios()
    render_site_and_landing()
    replace_og_pin(ROOT / "apps/site/public/assets/og.png")
    replace_og_pin(ROOT / "apps/landing/assets/og.png")
    print("logo novo renderizado")


if __name__ == "__main__":
    main()
