#!/usr/bin/env python3
"""extract-accent.py — Extracts the dominant saturated non-gray hex color from an image."""

import colorsys
import re
import shutil
import subprocess
import sys
from pathlib import Path


def boost_hex(rgb):
    r, g, b = rgb
    h, s, v = colorsys.rgb_to_hsv(r / 255.0, g / 255.0, b / 255.0)
    if v < 0.58:
        v = 0.68
    r2, g2, b2 = colorsys.hsv_to_rgb(h, max(s, 0.48), v)
    return "#{:02x}{:02x}{:02x}".format(int(r2 * 255), int(g2 * 255), int(b2 * 255))


def pick_best_colors(rgb_counts):
    """Return top two distinct vibrant hex colors (primary, secondary) from quantized RGB counts."""
    scored = []
    for (r, g, b), count in rgb_counts:
        h, s, v = colorsys.rgb_to_hsv(r / 255.0, g / 255.0, b / 255.0)
        if v < 0.22 or v > 0.96 or s < 0.28:
            continue
        score = (s ** 1.6) * (0.4 + v) * (count ** 0.35)
        scored.append((score, h, (r, g, b)))

    if not scored:
        return None, None
    scored.sort(key=lambda x: x[0], reverse=True)
    _, h1, rgb1 = scored[0]
    hex1 = boost_hex(rgb1)
    hex2 = None
    for _, h2, rgb2 in scored[1:]:
        dh = min(abs(h1 - h2), 1.0 - abs(h1 - h2))
        if dh >= 0.08:
            hex2 = boost_hex(rgb2)
            break
    if not hex2:
        r, g, b = rgb1
        h, s, v = colorsys.rgb_to_hsv(r / 255.0, g / 255.0, b / 255.0)
        r2, g2, b2 = colorsys.hsv_to_rgb((h + 0.14) % 1.0, max(s, 0.55), max(v, 0.72))
        hex2 = "#{:02x}{:02x}{:02x}".format(int(r2 * 255), int(g2 * 255), int(b2 * 255))
    return hex1, hex2


def pick_best_color(rgb_counts):
    """Score candidate RGB tuples by vibrancy (saturation) and prevalence."""
    c1, _ = pick_best_colors(rgb_counts)
    return c1


def from_pillow(image_path):
    from PIL import Image

    with Image.open(image_path) as img:
        img = img.convert("RGB").resize((64, 64))
        quant = img.quantize(colors=16, method=Image.Quantize.MEDIANCUT).convert("RGB")
        counts = quant.getcolors(maxcolors=256) or []
        return pick_best_colors([(rgb, cnt) for cnt, rgb in counts])


def from_magick(image_path):
    im_bin = shutil.which("magick") or shutil.which("convert")
    if not im_bin:
        return None, None
    out = subprocess.check_output(
        [im_bin, str(image_path), "-resize", "64x64!", "-colors", "16", "-format", "%c", "histogram:info:-"],
        text=True,
        stderr=subprocess.DEVNULL,
    )
    rgb_counts = []
    for line in out.splitlines():
        m = re.search(r"^\s*(\d+):\s*\(\s*(\d+),\s*(\d+),\s*(\d+)", line)
        if m:
            cnt = int(m.group(1))
            rgb = (int(m.group(2)), int(m.group(3)), int(m.group(4)))
            rgb_counts.append((rgb, cnt))
    return pick_best_colors(rgb_counts)


def main():
    pair_mode = False
    args = sys.argv[1:]
    if args and args[0] == "--pair":
        pair_mode = True
        args = args[1:]
    if not args:
        sys.exit(1)
    path = Path(args[0])
    if not path.is_file():
        sys.exit(1)

    c1, c2 = None, None
    try:
        c1, c2 = from_pillow(path)
    except Exception:
        pass

    if not c1:
        try:
            c1, c2 = from_magick(path)
        except Exception:
            pass

    if pair_mode:
        print(f"{c1 or '#38bdf8'} {c2 or '#a855f7'}")
    else:
        if not c1:
            sys.exit(1)
        print(c1)


if __name__ == "__main__":
    main()
