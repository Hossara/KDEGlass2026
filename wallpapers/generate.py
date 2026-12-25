#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Moshajar contributors
# SPDX-License-Identifier: GPL-2.0-or-later
"""Render the two wallpapers: dunes by day and by night.

Usage: generate.py [HEIGHT [FOLDER]]. Needs numpy and Pillow; the results are committed.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

H = int(sys.argv[1]) if len(sys.argv) > 1 else 2160
W = H * 16 // 9
OUT = Path(sys.argv[2]) if len(sys.argv) > 2 else Path(__file__).resolve().parent / "Moshajar/contents"

# Colours from far to near: every pair goes from the crest of a dune downwards.
SCENES = {
    "images": dict(
        sky=[(0, "#b9d3f2"), (0.3, "#d6e2f5"), (0.52, "#f7e6df"), (0.7, "#ffe3cb")], stars=0, clouds=("#ffffff", 0.45),
        hills=("#c3b7d3", "#dcc6d2"), lit=("#fff4e4", "#eecbab"), low="#e2b697", shade=("#b79fc0", "#9d8fbd"),
        deep="#c3a6bd", glow="#e6c5cd", grain=0.8),
    "images_dark": dict(
        sky=[(0, "#16233f"), (0.3, "#2a3f63"), (0.52, "#4a6485"), (0.7, "#6d83a0")], stars=420, clouds=("#142038", 0.5),
        hills=("#1f2233", "#332f43"), lit=("#a3aec2", "#3d485d"), low="#222b3c", shade=("#11203f", "#070d1e"),
        deep="#0b142b", glow="#3b5380", grain=1.1),
}
u, v = np.meshgrid(np.arange(W, dtype=np.float32) / H, np.arange(H, dtype=np.float32) / H)
rng = np.random.default_rng(2026)


def linear(hexcolor):
    return (np.array([int(hexcolor[i:i + 2], 16) for i in (1, 3, 5)], np.float32) / 255) ** 2.2


def smoothstep(low, high, x):
    t = np.clip((x - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def curve(points, at, soft=0.05):
    """A smooth line through the points, which can go past the edges."""
    px, py = zip(*points)
    t = np.linspace(-1, 3, 8001)
    line = np.interp(t, px, py)
    kernel = np.exp(-0.5 * (np.arange(-1000, 1001) * (t[1] - t[0]) / soft) ** 2)
    line = np.convolve(np.pad(line, 1000, "edge"), kernel / kernel.sum(), "valid")
    return np.interp(at, t, line).astype(np.float32)


def noise(scale_x, scale_y, seed):
    """Soft clouds of one size."""
    grid = np.random.default_rng(seed).random((max(2, int(1 / scale_y) + 3), int(1.8 / scale_x) + 3)).astype(np.float32)
    x, y = u / scale_x, v / scale_y
    i, j = x.astype(int), y.astype(int)
    fx, fy = x - i, y - j
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    return (grid[j, i] * (1 - fx) + grid[j, i + 1] * fx) * (1 - fy) + (grid[j + 1, i] * (1 - fx) + grid[j + 1, i + 1] * fx) * fy


def over(image, color, alpha):
    alpha = np.asarray(alpha, np.float32)[..., None]
    return image * (1 - alpha) + color * alpha


def blend(a, b, t):
    return linear(a) + (linear(b) - linear(a)) * np.asarray(t, np.float32)[..., None]


def inside(distance, soft=0.0):
    """Coverage of a pixel by an edge at distance 0, in screen heights."""
    return smoothstep(-0.5 / H - soft, 0.5 / H + soft, distance)


def dune(image, c, outline, crest, reach, folds, dim=1.0):
    """A dune with light from the left: a bright and a dark side meet at the crest."""
    top = v - outline
    edge = crest - u  # > 0 on the bright side
    tilt = np.gradient(crest, axis=0) * H
    distance = np.abs(edge) / np.sqrt(1 + tilt ** 2)
    # Bright near the crest and the outline, softer below.
    light = np.exp(-distance / reach) * 0.75 + 0.5 * np.exp(-np.clip(top, 0, None) / 0.10)
    light = np.clip(light + folds, 0, 1)
    bright = blend(c["low"], c["lit"][1], np.clip(light * 2, 0, 1))
    bright = bright + (linear(c["lit"][0]) - bright) * smoothstep(0.4, 1.05, light)[..., None]
    dark = blend(c["shade"][0], c["shade"][1], smoothstep(0, 0.30, distance))
    dark = over(dark, linear(c["deep"]), smoothstep(0.25, 0.8, distance) * 0.8)
    dark = over(dark, linear(c["glow"]), 0.75 * np.exp(-distance / 0.018) + 0.35 * np.exp(-np.clip(top, 0, None) / 0.03))
    surface = over(dark, bright, inside(edge / np.sqrt(1 + tilt ** 2), 0.0012))
    return over(image, surface * dim, inside(top, 0.0006))


for folder, c in SCENES.items():
    stops, colors = zip(*c["sky"])
    sky = np.stack([np.interp(v[:, 0], stops, [linear(color)[i] for color in colors]) for i in range(3)], -1)
    image = np.repeat(sky[:, None].astype(np.float32), W, 1)
    drift = noise(0.42, 0.09, 5) * 0.6 + noise(0.17, 0.045, 6) * 0.3 + noise(0.07, 0.02, 7) * 0.1
    color, strength = c["clouds"]
    image = over(image, linear(color), strength * smoothstep(0.52, 0.85, drift) * smoothstep(0.55, 0.2, v))
    for x, y, size in zip(rng.random(c["stars"]) * W, rng.random(c["stars"]) ** 1.3 * 0.5 * H, rng.random(c["stars"]) ** 5):
        radius = (0.45 + 0.75 * size) * H / 2160
        x0, y0, r = int(x), int(y), int(4 * radius) + 2
        box = np.s_[max(0, y0 - r):y0 + r, max(0, x0 - r):x0 + r]
        spot = np.exp(-((u[box] * H - x) ** 2 + (v[box] * H - y) ** 2) / (2 * radius ** 2)) * (0.25 + 0.75 * size)
        image[box] = over(image[box], linear("#e8efff"), spot)

    # Far mountains in the haze.
    x = u[0]
    for i, (base, height) in enumerate(((0.545, 0.075), (0.585, 0.06))):
        ridge = sum(np.interp(x * f, np.arange(64), np.random.default_rng(40 + i * 7 + k).random(64)) / 2 ** k
                    for k, f in enumerate((5, 11, 23, 47)))
        ridge = base - height * (ridge / 1.9 - 0.25) * (0.35 + 0.65 * np.abs(x - 0.75) / 1.0)
        image = over(image, blend(c["hills"][1], c["hills"][0], smoothstep(0, 0.09, v - ridge) * (0.45 + 0.35 * i)),
                     inside(v - ridge, 0.0008) * (0.7 + 0.2 * i))

    # The big dune: its top is on the right, its crest swings down like an S.
    peak = 1.17
    outline = np.maximum(curve([(-1, .82), (0, .60), (.35, .52), (.72, .385), (1.0, .262), (1.2, .185), (3, -.5)], x, .07),
                         curve([(-1, -.6), (1.0, .10), (1.2, .205), (1.45, .335), (1.8, .47), (3, .9)], x, .05))
    crest = curve([(-1, peak), (.2, peak + .005), (.30, 1.13), (.42, .985), (.53, 1.05), (.64, 1.20), (.74, 1.17), (.86, .93),
                   (1.02, .62), (3, .3)], v[:, 0], .035)[:, None]
    folds = 0.10 * np.sin((v - 0.42 * (1.2 - u)) * 34 + 2.2 * u) * smoothstep(0.2, 0.75, crest - u) - 0.14 * smoothstep(0.15, 0.9, crest - u)
    image = dune(image, c, outline, crest, 0.17, folds)

    # The near dune comes in from the left and hides the foot of the big one.
    outline = curve([(-1, .52), (0, .705), (.28, .745), (.58, .845), (.95, .905), (1.3, .87), (1.8, .80), (3, .6)], x, .09)
    crest = curve([(-1, -.4), (.69, -.12), (.76, .28), (.84, .52), (.92, .60), (1.02, .50), (3, .2)], v[:, 0], .035)[:, None]
    folds = 0.07 * np.sin((v + 0.25 * u) * 60 + 3 * u) * smoothstep(0.04, 0.3, crest - u) - 0.10
    image = dune(image, c, outline, crest, 0.13, folds, 0.92)

    # Sand, and enough noise to hide steps in the soft gradients.
    pixels = 255 * np.clip(image, 0, 1) ** (1 / 2.2)
    pixels += rng.normal(0, c["grain"], (H, W, 1))
    path = OUT / folder / "3840x2160.jpg"
    path.parent.mkdir(parents=True, exist_ok=True)
    result = Image.fromarray(np.clip(pixels.round(), 0, 255).astype(np.uint8))
    result.save(path, quality=88, optimize=True)
    if folder == "images":
        result.resize((500, 281), Image.LANCZOS).save(OUT / "screenshot.jpg", quality=88)
