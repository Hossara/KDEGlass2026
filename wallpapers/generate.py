#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors
# SPDX-License-Identifier: GPL-2.0-or-later
"""Render the two wallpapers. Needs numpy and Pillow; the results are committed."""
from pathlib import Path

import numpy as np
from PIL import Image

W, H = 3840, 2160
OUT = Path(__file__).resolve().parent / "Glass2026/contents"
# x, y, radius (in screen heights), colour, strength
SCENES = {
    "images": ("#eef0fb", [
        (0.14, 0.18, 0.95, "#c3b8ff", 0.95), (0.86, 0.30, 0.85, "#ffc2dc", 0.95),
        (0.52, 1.04, 0.85, "#a9dcff", 1.00), (0.74, 0.88, 0.50, "#ffdcb8", 0.80),
        (0.40, 0.42, 0.45, "#ffffff", 0.70)]),
    "images_dark": ("#0a0e1f", [
        (0.17, 0.20, 0.85, "#5a3df0", 0.95), (0.91, 0.58, 0.80, "#e0438c", 0.92),
        (0.49, 1.08, 0.72, "#00a4dc", 0.95), (0.69, 0.86, 0.42, "#f0a040", 0.55),
        (0.46, 0.30, 0.50, "#0a0e1f", 0.70)]),
}


def linear(hexcolor):
    c = np.array([int(hexcolor[i:i + 2], 16) for i in (1, 3, 5)]) / 255
    return c ** 2.2


for folder, (base, blobs) in SCENES.items():
    y, x = np.mgrid[0:H, 0:W].astype(np.float32)
    x, y = x / H, y / H
    # A gentle warp keeps the blobs from looking like perfect circles.
    x, y = x + 0.035 * np.sin(3.1 * y + 0.7), y + 0.045 * np.sin(2.3 * x + 1.9)
    image = np.broadcast_to(linear(base), (H, W, 3)).astype(np.float32).copy()
    for bx, by, radius, color, strength in blobs:
        d = np.hypot(x - bx * W / H, y - by) / radius
        t = np.clip(1 - d, 0, 1)
        weight = (strength * t * t * (3 - 2 * t))[..., None]
        image = image * (1 - weight) + linear(color).astype(np.float32) * weight
    pixels = 255 * np.clip(image, 0, 1) ** (1 / 2.2)
    pixels += np.random.default_rng(2026).normal(0, 0.9, (H, W, 1))  # dither
    path = OUT / folder / f"{W}x{H}.jpg"
    path.parent.mkdir(parents=True, exist_ok=True)
    result = Image.fromarray(np.clip(pixels.round(), 0, 255).astype(np.uint8))
    result.save(path, quality=88, optimize=True)
    if folder == "images":
        result.resize((500, 281), Image.LANCZOS).save(OUT / "screenshot.jpg", quality=88)
