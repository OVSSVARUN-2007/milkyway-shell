#!/usr/bin/env python3
"""extract-accent.py — Extracts the dominant saturated non-gray hex color from an image."""

import colorsys
import re
import shutil
import subprocess
import sys
from pathlib import Path


def pick_best_color(rgb_counts):
    """Score candidate RGB tuples by vibrancy (saturation) and prevalence."""
    best_rgb = None
    best_score = -1.0
    for (r, g, b), count in rgb_counts:
        h, s, v = colorsys.rgb_to_hsv(r / 255.0, g / 255.0, b / 255.0)
        # Skip near-black, near-white, and low-saturation grays
        if v < 0.22 or v > 0.96 or s < 0.28:
            continue
        # Boost mid-high brightness and strong saturation
        score = (s ** 1.6) * (0.4 + v) * (count ** 0.35)
        if score > best_score:
            best_score = score
            best_rgb = (r, g, b)

    if best_rgb is None:
        return None
    # Ensure comfortable luminance so text/glow looks crisp on dark glass
    r, g, b = best_rgb
    h, s, v = colorsys.rgb_to_hsv(r / 255.0, g / 255.0, b / 255.0)
    if v < 0.55:
        v = 0.65
    r2, g2, b2 = colorsys.hsv_to_rgb(h, max(s, 0.45), v)
    return "#{:02x}{:02x}{:02x}".format(int(r2 * 255), int(g2 * 255), int(b2 * 255))


def from_pillow(image_path):
    from PIL import Image

    with Image.open(image_path) as img:
        img = img.convert("RGB").resize((64, 64))
        quant = img.quantize(colors=16, method=Image.Quantize.MEDIANCUT).convert("RGB")
        counts = quant.getcolors(maxcolors=256) or []
        return pick_best_color([(rgb, cnt) for cnt, rgb in counts])


def from_magick(image_path):
    im_bin = shutil.which("magick") or shutil.which("convert")
    if not im_bin:
        return None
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
    return pick_best_color(rgb_counts)


def main():
    if len(sys.argv) < 2:
        sys.exit(1)
    path = Path(sys.argv[1])
    if not path.is_file():
        sys.exit(1)

    color = None
    try:
        color = from_pillow(path)
    except Exception:
        pass

    if not color:
        try:
            color = from_magick(path)
        except Exception:
            pass

    if not color:
        sys.exit(1)
    print(color)


if __name__ == "__main__":
    main()
