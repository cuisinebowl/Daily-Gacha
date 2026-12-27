#!/usr/bin/env python3
"""Generate 每日二游 brand icons for Android and Windows from one master design.

The design matches the in-app logo: a cream bell on the app's green, with an
amber check badge. Requires Pillow and the Material Icons font shipped with the
local Flutter SDK (override the font path with --font).

Outputs:
  - docs/assets/app_icon_1024.png (master, for release notes)
  - app/android/app/src/main/res/mipmap-*/ic_launcher.png (legacy launcher)
  - app/android/app/src/main/res/mipmap-*/ic_launcher_foreground.png (adaptive)
  - mipmap-anydpi-v26/ic_launcher.xml + values/colors.xml (adaptive icon)
  - app/windows/runner/resources/app_icon.ico (exe, tray and installer icon)

Usage: python tools/make_brand_icons.py [--font PATH]
"""
from __future__ import annotations

import argparse
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
ANDROID_RES = ROOT / "app" / "android" / "app" / "src" / "main" / "res"
WINDOWS_ICO = ROOT / "app" / "windows" / "runner" / "resources" / "app_icon.ico"
DOC_MASTER = ROOT / "docs" / "assets" / "app_icon_1024.png"
DEFAULT_FONT = (
    ROOT / ".tools" / "flutter" / "bin" / "cache" / "artifacts" / "material_fonts"
    / "materialicons-regular.otf"
)

SIZE = 1024
SS = 3
GREEN = (36, 100, 77, 255)        # AppColors.green #24644D
CREAM = (255, 249, 238, 255)
AMBER = (243, 189, 86, 255)
DARK_GREEN = (30, 86, 67, 255)
BELL_CP = 0xF002A                 # MaterialIcons notifications_rounded
CHECK_CP = 0xF636                  # MaterialIcons check_rounded

LEGACY_SIZES = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
ADAPTIVE_SIZES = {"mdpi": 108, "hdpi": 162, "xhdpi": 216, "xxhdpi": 324, "xxxhdpi": 432}
ICO_SIZES = [16, 24, 32, 48, 64, 128, 256]
# Adaptive icon layer is 108dp; keep the artwork inside the 66dp safe circle.
ADAPTIVE_SAFE_RADIUS = 305.0


def glyph(draw: ImageDraw.ImageDraw, center: tuple[float, float], cp: int,
          size: int, fill: tuple[int, int, int, int], font_path: Path) -> None:
    font = ImageFont.truetype(str(font_path), size)
    ch = chr(cp)
    box = draw.textbbox((0, 0), ch, font=font)
    w, h = box[2] - box[0], box[3] - box[1]
    draw.text((center[0] - box[0] - w / 2, center[1] - box[1] - h / 2), ch, font=font, fill=fill)


def make_art(font_path: Path) -> Image.Image:
    """Bell + amber check badge on a transparent 1024 canvas, centred on its bbox."""
    art = Image.new("RGBA", (SIZE * SS, SIZE * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(art)
    glyph(d, (SIZE * SS / 2, 452 * SS), BELL_CP, 600 * SS, CREAM, font_path)

    cx, cy, r = 704 * SS, 686 * SS, 122 * SS
    ring = 18 * SS
    d.ellipse([cx - r - ring, cy - r - ring, cx + r + ring, cy + r + ring], fill=GREEN)
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=AMBER)
    glyph(d, (cx, cy - 2 * SS), CHECK_CP, 188 * SS, DARK_GREEN, font_path)

    art = art.resize((SIZE, SIZE), Image.LANCZOS)
    bbox = art.getbbox()
    if bbox is None:
        raise RuntimeError("empty artwork")
    left, top, right, bottom = bbox
    cx0, cy0 = (left + right) / 2, (top + bottom) / 2
    centred = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    centred.alpha_composite(art, (round(SIZE / 2 - cx0), round(SIZE / 2 - cy0)))
    return centred


def make_master(art: Image.Image) -> Image.Image:
    master = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    d = ImageDraw.Draw(master)
    inset = 28
    d.rounded_rectangle([inset, inset, SIZE - inset, SIZE - inset], radius=232, fill=GREEN)
    master.alpha_composite(art)
    return master


def max_opaque_radius(art: Image.Image) -> float:
    alpha = art.getchannel("A")
    pixels = alpha.load()
    cx = cy = SIZE / 2
    worst = 0.0
    for y in range(0, SIZE, 2):
        for x in range(0, SIZE, 2):
            if pixels[x, y] > 8:
                r = math.hypot(x - cx, y - cy)
                if r > worst:
                    worst = r
    return worst


def make_adaptive_foreground(art: Image.Image) -> Image.Image:
    worst = max_opaque_radius(art)
    scale = min(1.0, ADAPTIVE_SAFE_RADIUS / worst) if worst else 1.0
    inner = round(SIZE * scale)
    resized = art.resize((inner, inner), Image.LANCZOS)
    fg = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    fg.alpha_composite(resized, ((SIZE - inner) // 2, (SIZE - inner) // 2))
    return fg


def write_android_xml() -> None:
    adaptive_dir = ANDROID_RES / "mipmap-anydpi-v26"
    adaptive_dir.mkdir(parents=True, exist_ok=True)
    (adaptive_dir / "ic_launcher.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@color/ic_launcher_background" />\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
        '</adaptive-icon>\n',
        encoding="utf-8",
    )
    values = ANDROID_RES / "values"
    values.mkdir(parents=True, exist_ok=True)
    (values / "colors.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<resources>\n'
        '    <color name="ic_launcher_background">#24644D</color>\n'
        '</resources>\n',
        encoding="utf-8",
    )


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--font", type=Path, default=DEFAULT_FONT)
    args = parser.parse_args()
    if not args.font.is_file():
        raise SystemExit(f"Material Icons font not found: {args.font}")

    art = make_art(args.font)
    master = make_master(art)
    foreground = make_adaptive_foreground(art)

    DOC_MASTER.parent.mkdir(parents=True, exist_ok=True)
    master.save(DOC_MASTER, optimize=True)

    for bucket, px in LEGACY_SIZES.items():
        folder = ANDROID_RES / f"mipmap-{bucket}"
        folder.mkdir(parents=True, exist_ok=True)
        master.resize((px, px), Image.LANCZOS).save(folder / "ic_launcher.png", optimize=True)
    for bucket, px in ADAPTIVE_SIZES.items():
        folder = ANDROID_RES / f"mipmap-{bucket}"
        folder.mkdir(parents=True, exist_ok=True)
        foreground.resize((px, px), Image.LANCZOS).save(
            folder / "ic_launcher_foreground.png", optimize=True
        )
    write_android_xml()

    ico_base = master.resize((256, 256), Image.LANCZOS)
    ico_base.save(WINDOWS_ICO, format="ICO", sizes=[(s, s) for s in ICO_SIZES])

    print(f"font: {args.font}")
    print(f"master: {DOC_MASTER.relative_to(ROOT)}")
    print(f"legacy launcher sizes: {LEGACY_SIZES}")
    print(f"adaptive foreground sizes: {ADAPTIVE_SIZES}")
    print(f"windows ico sizes: {ICO_SIZES}")


if __name__ == "__main__":
    main()
