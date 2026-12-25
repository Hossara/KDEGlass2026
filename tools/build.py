#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Moshajar contributors
# SPDX-License-Identifier: GPL-2.0-or-later
"""Generate the Moshajar theme files from moshajar.conf.

Only the Python standard library is used. The output directory mirrors
$XDG_DATA_HOME, so installing is a plain copy.
"""
import argparse
import configparser
import json
import re
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
VERSION = "1.0.0"
STYLE = "Moshajar"
AUTHORS = [{"Name": "Moshajar contributors"}]

# Neutral palettes. "bg" tints the glass, so it stays close to the wallpapers.
PALETTE = {
    "Light": dict(
        window="#f3f4fa", window_alt="#e9ebf4", view="#ffffff", view_alt="#f6f7fc",
        button="#fcfcff", button_alt="#e6e9f4", tooltip="#f9faff",
        text="#1b1d28", dim="#5c6072", header="#eceef7", header_inactive="#f3f4fa",
        neg="#c9252d", neu="#9a5b00", pos="#1a7f37", visited="#7a3fc4",
    ),
    "Dark": dict(
        window="#101a2f", window_alt="#16233d", view="#0a1222", view_alt="#0f1a2e",
        button="#1d2c4a", button_alt="#26385b", tooltip="#15213a",
        text="#eef3fc", dim="#9dabc6", header="#14203a", header_inactive="#101a2f",
        neg="#ff6961", neu="#ffb340", pos="#4cd97b", visited="#c59bff",
    ),
}


# ---------------------------------------------------------------- settings

RANGES = {
    "opacity": (5, 100), "bar_opacity": (0, 100), "solid_opacity": (5, 100), "rim": (0, 200),
    "shadow_size": (0, 64), "shadow_strength": (0, 100),
    "blur": (1, 15), "grain": (0, 40), "refraction": (0, 80), "edge_width": (2, 40),
    "edge_light": (0, 100), "dispersion": (0, 60), "saturation": (100, 300),
    "popup_radius": (2, 40), "dock_radius": (2, 40), "window_radius": (0, 30), "control_radius": (2, 20),
    "titlebar_opacity": (10, 100), "menu_opacity": (10, 100),
    "dock_zoom": (100, 200), "dock_height": (36, 128), "dock_spacing": (4, 32), "bar_height": (22, 64),
    "animation_length": (0, 400),
}
CHOICES = {
    "bar_style": ("clear", "frosted"),
    "window_style": ("lights", "squares", "glyphs", "breeze"),
    "buttons": ("left", "right"),
    "dock_style": ("floating", "attached", "taskbar"),
    "dock_position": ("bottom", "left", "right"),
    "dock_hiding": ("none", "dodge", "auto"),
    "dock_maximized": ("round", "join"),
    "dock_launcher": ("glass", "kde"),
    "minimize_effect": ("lamp", "squash", "none"),
}
SWITCHES = ("dock_magnify", "wobbly_windows", "kde_style", "floating_sidebar", "gtk_theme", "wallpaper")
COLORS = ("accent_light", "accent_dark")

# Names and hints for the settings app.
SECTIONS = {
    "glass": "Glass", "liquid": "Liquid effect", "shape": "Corners", "color": "Colours", "window": "Windows",
    "dock": "Dock and panels", "motion": "Motion", "apps": "Apps", "desktop": "Desktop",
}
LABELS = {
    "opacity": ("Glass opacity", "Lower is clearer, higher is easier to read"),
    "bar_opacity": ("Menu bar opacity", "The bar at the top of the screen"),
    "bar_style": ("Menu bar style", "Clear melts into the wallpaper"),
    "solid_opacity": ("Opacity behind maximised windows", "For panels set to adaptive"),
    "rim": ("Bright rim", "0 turns it off"),
    "shadow_size": ("Shadow size", ""), "shadow_strength": ("Shadow strength", "0 turns shadows off"),
    "blur": ("Blur", "10 and above costs one more GPU pass"),
    "grain": ("Frosted grain", ""),
    "refraction": ("Refraction", "How far the edge bends what is behind it"),
    "edge_width": ("Edge width", "Width of the curved edge"),
    "edge_light": ("Edge light", ""), "dispersion": ("Colour fringing", "0 is a little faster"),
    "saturation": ("Colour saturation", "100 is neutral"),
    "popup_radius": ("Popups", ""), "dock_radius": ("Dock", ""), "window_radius": ("Windows", ""),
    "control_radius": ("Buttons and fields", "Also in KDE and GTK apps, see Apps"),
    "accent_light": ("Accent, light theme", ""), "accent_dark": ("Accent, dark theme", ""),
    "window_style": ("Window style", ""), "buttons": ("Button side", ""),
    "titlebar_opacity": ("Title bar opacity", ""), "menu_opacity": ("Menu opacity", ""),
    "dock_style": ("Dock style", ""), "dock_position": ("Position", "A taskbar is always at the bottom"),
    "dock_magnify": ("Magnify icons under the pointer", "Without it the dock has window previews"),
    "dock_zoom": ("Magnified icon size", ""), "dock_height": ("Dock height", ""),
    "dock_spacing": ("Space between icons", ""),
    "bar_height": ("Menu bar height", ""), "dock_hiding": ("Hide the dock", ""),
    "dock_launcher": ("App launcher in the dock", "Needs less time to open than Plasma's own"),
    "dock_maximized": ("Next to a maximised window", "For a floating dock that is always visible"),
    "animation_length": ("Animation length", "0 turns animations off"),
    "minimize_effect": ("Minimise effect", ""), "wobbly_windows": ("Wobbly windows", ""),
    "kde_style": ("Glass buttons and fields in KDE apps", "System Settings, Dolphin and others"),
    "floating_sidebar": ("Floating sidebar in System Settings and Dolphin", "Needs the glass buttons and fields"),
    "gtk_theme": ("Matching theme for GTK apps", ""),
    "wallpaper": ("Use the Moshajar wallpaper", "Off keeps the wallpaper you have"),
}
CHOICE_LABELS = {
    "clear": "Clear", "frosted": "Frosted glass",
    "lights": "Red, yellow and green lights", "squares": "Grey squares", "glyphs": "Plain symbols",
    "breeze": "KDE Breeze", "floating": "Menu bar and floating dock", "attached": "Menu bar and attached dock",
    "taskbar": "One taskbar", "none": "None", "dodge": "When a window needs the space", "auto": "Always",
    "glass": "Moshajar Launcher", "kde": "Plasma's Application Dashboard",
    "round": "Stay floating and round", "join": "Join the screen edge",
    "lamp": "Lamp", "squash": "Squash", "left": "Left", "right": "Right", "bottom": "Bottom",
}
PIXELS = {"shadow_size", "refraction", "edge_width", "popup_radius", "dock_radius", "window_radius", "control_radius",
          "dock_height", "dock_spacing", "bar_height"}
PLAIN = {"blur", "grain"}
# Turning the menu bar and dock into a taskbar, or back, creates the panels again.
REPLACES_PANELS = {"dock_style"}


class SettingsError(Exception):
    pass


def load_settings(path, overrides, user=None):
    """Values of moshajar.conf, changed by the user's saved settings, changed by --set."""
    base = read_settings(path, [])
    saved = []
    if user and user.exists():
        cp = configparser.ConfigParser(inline_comment_prefixes=None)
        cp.read(user, encoding="utf-8")
        for key, value in cp["settings"].items() if "settings" in cp else ():
            try:  # one stale value must not block an update
                read_settings(path, [f"{key}={value}"])
                saved.append(f"{key}={value}")
            except SettingsError as error:
                print(f"{user}: ignored, {error}", file=sys.stderr)
    return base, read_settings(path, saved + overrides)


def as_text(value):
    return ("yes" if value else "no") if isinstance(value, bool) else str(value)


def save_settings(user, base, cfg):
    """Keeps only what differs from moshajar.conf, so new defaults still arrive."""
    changed = [f"{key} = {as_text(value)}\n" for key, value in cfg.items() if value != base[key]]
    user.parent.mkdir(parents=True, exist_ok=True)
    temp = user.with_name(user.name + ".new")
    temp.write_text("# Your Moshajar settings, see moshajar.conf for all of them.\n[settings]\n" + "".join(changed),
                    encoding="utf-8")
    temp.replace(user)


def describe(path, base, cfg):
    """Everything the settings app shows."""
    cp = configparser.ConfigParser(inline_comment_prefixes=None)
    cp.read(path, encoding="utf-8")
    sections = []
    for section in cp.sections():
        items = []
        for key in cp[section]:
            label, hint = LABELS[key]
            item = {"key": key, "label": label, "hint": hint, "value": as_text(cfg[key]),
                    "standard": as_text(base[key]), "replaces_panels": key in REPLACES_PANELS}
            if key in RANGES:
                item |= {"type": "range", "low": RANGES[key][0], "high": RANGES[key][1],
                         "unit": " px" if key in PIXELS else "" if key in PLAIN else " %"}
            elif key in CHOICES:
                item |= {"type": "choice", "choices": [{"value": v, "text": CHOICE_LABELS[v]} for v in CHOICES[key]]}
            else:
                item["type"] = "switch" if key in SWITCHES else "color"
            items.append(item)
        sections.append({"title": SECTIONS[section], "items": items})
    return sections


def read_settings(path, overrides):
    cp = configparser.ConfigParser(inline_comment_prefixes=None)
    with open(path, encoding="utf-8") as fh:
        cp.read_file(fh)
    section_of = {key: sec for sec in cp.sections() for key in cp[sec]}
    for item in overrides:
        key, sep, value = item.partition("=")
        key, value = key.strip().lower(), value.strip()
        if not sep:
            raise SettingsError(f"--set needs name=value, got '{item}'")
        if key == "accent":
            cp["color"]["accent_light"] = cp["color"]["accent_dark"] = value
        elif key in section_of:
            cp[section_of[key]][key] = value
        else:
            names = ", ".join(sorted([*section_of, "accent"]))
            raise SettingsError(f"unknown setting '{key}'. Known settings: {names}")

    out = {}
    for key, raw in ((k, v) for sec in cp.sections() for k, v in cp[sec].items()):
        if key in RANGES:
            low, high = RANGES[key]
            try:
                value = int(raw)
            except ValueError:
                raise SettingsError(f"{key} must be a whole number, got '{raw}'") from None
            if not low <= value <= high:
                raise SettingsError(f"{key} must be between {low} and {high}, got {value}")
        elif key in CHOICES:
            value = raw.lower()
            if value not in CHOICES[key]:
                raise SettingsError(f"{key} must be one of {', '.join(CHOICES[key])}, got '{raw}'")
        elif key in SWITCHES:
            value = configparser.ConfigParser.BOOLEAN_STATES.get(raw.lower())
            if value is None:
                raise SettingsError(f"{key} must be yes or no, got '{raw}'")
        elif key in COLORS:
            if not re.fullmatch(r"#[0-9a-fA-F]{6}", raw):
                raise SettingsError(f"{key} must look like #0071e3, got '{raw}'")
            value = raw.lower()
        else:
            raise SettingsError(f"unknown setting '{key}'")
        out[key] = value
    missing = {*RANGES, *CHOICES, *SWITCHES, *COLORS} - out.keys()
    if missing:
        raise SettingsError(f"missing from {path}: {', '.join(sorted(missing))}")
    return out


# --------------------------------------------------------------------- svg

def n(value):
    return f"{value:.3f}".rstrip("0").rstrip(".")


def attrs(fill, opacity):
    """Fill attributes. A name such as "Text" follows the colour scheme."""
    if fill.startswith("#") or fill.startswith("url("):
        head = f'fill="{fill}"'
    else:
        head = f'class="ColorScheme-{fill}" fill="currentColor"'
    return head + (f' fill-opacity="{n(opacity)}"' if opacity < 1 else "")


class Svg:
    """Small SVG writer that lays named elements out left to right."""

    CSS = ("<style id=\"current-color-scheme\" type=\"text/css\">"
           ".ColorScheme-Text{color:#1b1d28}.ColorScheme-Background{color:#f3f4fa}"
           ".ColorScheme-Highlight{color:#0071e3}.ColorScheme-ViewBackground{color:#fff}"
           ".ColorScheme-ButtonBackground{color:#fcfcff}.ColorScheme-NeutralText{color:#9a5b00}"
           "</style>")

    def __init__(self):
        self.defs, self.body = [], []
        self.x = self.width = self.height = 0
        self.row = 0
        self.gradients = 0

    def gradient(self, kind, geometry, stops):
        self.gradients += 1
        name = f"g{self.gradients}"
        inner = "".join(
            f'<stop offset="{n(o)}" stop-color="{c}" stop-opacity="{n(a)}"/>' for o, c, a in stops)
        self.defs.append(
            f'<{kind}Gradient id="{name}" gradientUnits="userSpaceOnUse" {geometry}>{inner}</{kind}Gradient>')
        return f"url(#{name})"

    def add(self, name, w, h, shapes):
        """Add an element of exactly w x h; shapes are drawn relative to it."""
        # The transparent rect pins the bounding box KSvg uses for sizing.
        self.body.append(
            f'<g id="{name}" transform="translate({n(self.x)} {n(self.row)})">'
            f'<rect width="{n(w)}" height="{n(h)}" fill="#000" fill-opacity="0"/>{"".join(shapes)}</g>')
        self.x += w + 2
        self.width = max(self.width, self.x)
        self.height = max(self.height, self.row + h)

    def hint(self, name, w=1, h=1):
        self.body.append(
            f'<rect id="{name}" x="{n(self.x)}" y="{n(self.row)}" width="{n(w)}" height="{n(h)}" '
            'fill="#000" fill-opacity="0"/>')
        self.x += w + 2
        self.width = max(self.width, self.x)
        self.height = max(self.height, self.row + h)

    def newline(self):
        self.x, self.row = 0, self.height + 4

    def margins(self, prefix, kind, top, right=None, bottom=None, left=None):
        right = top if right is None else right
        bottom = top if bottom is None else bottom
        left = right if left is None else left
        for side, value in (("top", top), ("bottom", bottom)):
            self.hint(f"{prefix}hint-{side}-{kind}", 1, value)
        for side, value in (("left", left), ("right", right)):
            self.hint(f"{prefix}hint-{side}-{kind}", value, 1)

    def __str__(self):
        w, h = n(max(self.width, 1)), n(max(self.height, 1))
        return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">'
                f'<defs>{self.CSS}{"".join(self.defs)}</defs>{"".join(self.body)}</svg>\n')


CORNERS = {  # corner -> (sign x, sign y); the arc centre is the inner corner
    "topleft": (0, 0), "topright": (1, 0), "bottomleft": (0, 1), "bottomright": (1, 1)}


def wedge(right, bottom, r, outer):
    """Quarter disc of radius `outer` inside an r x r corner tile."""
    cx, cy = (0 if right else r), (0 if bottom else r)
    sx, sy = (1 if right else -1), (1 if bottom else -1)
    sweep = 1 if right == bottom else 0
    return (f"M{n(cx)} {n(cy)}L{n(cx + sx * outer)} {n(cy)}"
            f"A{n(outer)} {n(outer)} 0 0 {sweep} {n(cx)} {n(cy + sy * outer)}Z")


def ring(right, bottom, r, outer, inner):
    """Quarter ring between two radii inside an r x r corner tile."""
    cx, cy = (0 if right else r), (0 if bottom else r)
    sx, sy = (1 if right else -1), (1 if bottom else -1)
    sweep = 1 if right == bottom else 0
    return (f"M{n(cx + sx * outer)} {n(cy)}"
            f"A{n(outer)} {n(outer)} 0 0 {sweep} {n(cx)} {n(cy + sy * outer)}"
            f"L{n(cx)} {n(cy + sy * inner)}"
            f"A{n(inner)} {n(inner)} 0 0 {1 - sweep} {n(cx + sx * inner)} {n(cy)}Z")


def frame(svg, prefix, r, fill, opacity, edge=0.0, rim=0.0, edge_fill="Text", span=24):
    """Nine-slice rounded frame.

    edge: opacity of the 1px outer hairline, drawn in the text colour so it is
          dark on light glass and light on dark glass.
    rim:  strength of the white specular line just inside it: brightest on top,
          faint on the sides, with a soft echo at the bottom.
    """
    svg.newline()
    p = f"{prefix}-" if prefix else ""
    base = attrs(fill, opacity)
    line = attrs(edge_fill, edge)
    bright = {"top": rim, "side": rim * 0.35, "bottom": rim * 0.5}

    svg.add(f"{p}center", span, span, [f'<rect width="{span}" height="{span}" {base}/>'])
    for side in ("top", "bottom", "left", "right"):
        flat = side in ("top", "bottom")
        w, h = (span, r) if flat else (r, span)
        shapes = [f'<rect width="{n(w)}" height="{n(h)}" {base}/>']

        def strip(offset):
            pos = offset if side in ("top", "left") else r - 1 - offset
            return (f'<rect y="{n(pos)}" width="{n(w)}" height="1" ' if flat
                    else f'<rect x="{n(pos)}" width="1" height="{n(h)}" ')
        if edge:
            shapes.append(strip(0) + line + "/>")
        if rim:
            level = bright[side if flat else "side"]
            shapes.append(strip(1 if edge else 0) + attrs("#ffffff", level) + "/>")
        svg.add(f"{p}{side}", w, h, shapes)
    for corner, (right, bottom) in CORNERS.items():
        shapes = [f'<path d="{wedge(right, bottom, r, r)}" {base}/>']
        if edge:
            shapes.append(f'<path d="{ring(right, bottom, r, r, r - 1)}" {line}/>')
        if rim:
            outer = r - (1 if edge else 0)
            # Fade from the horizontal edge's brightness to the side's.
            cx, cy = (0 if right else r), (0 if bottom else r)
            end = "bottom" if bottom else "top"
            y_edge = r if bottom else 0
            paint = svg.gradient("linear", f'x1="{n(cx)}" y1="{n(y_edge)}" x2="{n(cx)}" y2="{n(cy)}"',
                                 [(0, "#ffffff", min(bright[end], 1)), (1, "#ffffff", min(bright["side"], 1))])
            shapes.append(f'<path d="{ring(right, bottom, r, outer, outer - 1)}" {attrs(paint, 1)}/>')
        svg.add(f"{p}{corner}", r, r, shapes)


def fading_bar(svg, prefix, r, top, bottom):
    """Square bar without any edge, whose tint runs from top to bottom."""
    svg.newline()
    middle = (top + bottom) / 2
    for row, start, end in (("top", top, top), ("", top, middle), ("bottom", middle, bottom)):
        # Gradients cannot follow the colour scheme, one pixel high steps can.
        steps = [f'<rect y="{y}" width="{r}" height="1" {attrs("Background", start + (end - start) * (y + 0.5) / r)}/>'
                 for y in range(r)]
        for column in ("left", "", "right"):
            svg.add(f"{prefix}-{row}{column}" if row or column else f"{prefix}-center", r, r, steps)


def dock_metrics(cfg):
    """Sizes in the dock: free space above and below an icon, icon, tile around it."""
    height, spacing = cfg["dock_height"], cfg["dock_spacing"]
    pad = max(5, min(round(height * 0.14), 12))
    icon = height - 2 * pad
    around = max(1, min((spacing - 2) // 2, pad - 3))
    return {"pad": pad, "icon": icon, "pitch": icon + spacing, "gap_across": pad - around,
            "gap_along": (spacing - 2 * around) / 2}


def tile(svg, prefix, r, gap_x, gap_y, fill, opacity, rim=0.0):
    """Rounded tile with free space around it, inside its own frame."""
    svg.newline()
    span, paint = 16, attrs(fill, opacity)
    svg.add(f"{prefix}-center", span, span, [f'<rect width="{span}" height="{span}" {paint}/>'])
    for side in ("top", "bottom", "left", "right"):
        flat = side in ("top", "bottom")
        gap = gap_y if flat else gap_x
        at = gap if side in ("top", "left") else 0
        shapes = [f'<rect y="{n(at)}" width="{span}" height="{r}" {paint}/>' if flat
                  else f'<rect x="{n(at)}" width="{r}" height="{span}" {paint}/>']
        if rim and side == "top":
            shapes.append(f'<rect y="{n(at)}" width="{span}" height="1" {attrs("#ffffff", rim)}/>')
        svg.add(f"{prefix}-{side}", span if flat else r + gap, r + gap if flat else span, shapes)
    for corner, (right, bottom) in CORNERS.items():
        shapes = [f'<path d="{wedge(right, bottom, r, r)}" {paint}/>']
        if rim and not bottom:
            light = svg.gradient("linear", f'x1="0" y1="0" x2="0" y2="{r}"', [(0, "#ffffff", rim), (1, "#ffffff", 0)])
            shapes.append(f'<path d="{ring(right, bottom, r, r, r - 1)}" {attrs(light, 1)}/>')
        svg.add(f"{prefix}-{corner}", r + gap_x, r + gap_y, [
            f'<g transform="translate({n(0 if right else gap_x)} {n(0 if bottom else gap_y)})">{"".join(shapes)}</g>'])


def shadow(svg, r, size, strength, drop):
    """Drop shadow tiles, cut out under the glass so it never looks dirty."""
    svg.newline()
    if size <= 0 or strength <= 0:
        for name in ("center", "top", "bottom", "left", "right", *CORNERS):
            svg.add(f"shadow-{name}", 1, 1, [])
        svg.margins("shadow-", "margin", 0.001)
        return
    drop = min(drop, size - 1)
    full = r + size

    def level(distance):  # distance outside the shadow's own edge
        t = max(0.0, min(1.0, distance / size))
        return strength * (1 - t) ** 2.4
    steps = [i / 10 for i in range(11)]
    radial = [(0, "#000000", strength), (r / full, "#000000", strength)]
    radial += [((r + size * t) / full, "#000000", level(size * t)) for t in steps[1:]]
    linear = [(t, "#000000", level(size * (1 - t))) for t in steps]
    span = 16
    top, bottom = size - drop, size + drop

    svg.add("shadow-center", span, span, [])
    paint = svg.gradient("linear", f'x1="0" y1="0" x2="0" y2="{size}"', linear)
    svg.add("shadow-top", span, top, [f'<rect width="{span}" height="{top}" {attrs(paint, 1)}/>'])
    paint = svg.gradient("linear", f'x1="0" y1="{bottom}" x2="0" y2="{drop}"', linear)
    svg.add("shadow-bottom", span, bottom, [
        f'<rect width="{span}" height="{drop}" {attrs("#000000", strength)}/>'
        f'<rect y="{drop}" width="{span}" height="{size}" {attrs(paint, 1)}/>'])
    paint = svg.gradient("linear", f'x1="0" y1="0" x2="{size}" y2="0"', linear)
    svg.add("shadow-left", size, span, [f'<rect width="{size}" height="{span}" {attrs(paint, 1)}/>'])
    paint = svg.gradient("linear", f'x1="{size}" y1="0" x2="0" y2="0"', linear)
    svg.add("shadow-right", size, span, [f'<rect width="{size}" height="{span}" {attrs(paint, 1)}/>'])

    for corner, (right, low) in CORNERS.items():
        cx, cy = (0 if right else full), (0 if low else full)
        paint = svg.gradient("radial", f'cx="{cx}" cy="{cy}" r="{full}"', radial)
        # Outline of the glass itself inside this tile, shifted up by `drop`.
        gx = r if right else size           # glass side edge
        gy = r - drop if low else size - drop  # glass top or bottom edge
        ay = gy - r if low else gy + r      # arc centre
        x_in = 0 if right else full
        y_in = 0 if low else full
        sweep = 1 if right == low else 0
        if low and ay < 0:
            # The arc starts above the tile; begin where it crosses the edge.
            dx = (r * r - ay * ay) ** 0.5
            sx = cx + dx if right else cx - dx
            cut = f"M{x_in} 0L{n(sx)} 0A{r} {r} 0 0 {sweep} {cx} {n(gy)}Z" if gy > 0 else ""
        else:
            cut = f"M{x_in} {y_in}L{gx} {y_in}L{gx} {n(ay)}A{r} {r} 0 0 {sweep} {cx} {n(gy)}Z"
        svg.add(f"shadow-{corner}", full, full, [
            f'<path fill-rule="evenodd" d="M0 0H{full}V{full}H0Z{cut}" {attrs(paint, 1)}/>'])
    svg.margins("shadow-", "margin", top, size, bottom, size)


# ------------------------------------------------------------ plasma style

def glass_surface(cfg, r, opacity, padding, with_shadow=True, north=None):
    rim = cfg["rim"] / 100
    svg = Svg()
    base_r = r
    if north is not None:
        # Plasma cannot make a panel thinner than two corners, and it checks a
        # new menu bar against the frame without prefix. Docks get their own.
        base_r = min(r, cfg["bar_height"] // 2)
        for side in ("south-", "west-", "east-"):
            frame(svg, side[:-1], r, "Background", opacity, edge=0.14, rim=min(0.42 * rim, 1))
            frame(svg, side + "mask", r, "#000000", 1)
        # The menu bar is flatter and clearer.
        if cfg["bar_style"] == "clear":
            fading_bar(svg, "north", base_r, north, north if north == opacity else 0)
        else:
            frame(svg, "north", base_r, "Background", north, edge=0.10, rim=min(0.22 * rim, 1))
        frame(svg, "north-mask", base_r, "#000000", 1)
    frame(svg, "", base_r, "Background", opacity, edge=0.14, rim=min(0.42 * rim, 1))
    frame(svg, "mask", base_r, "#000000", 1)
    svg.newline()
    svg.margins("", "margin", padding)
    if north is not None:
        svg.margins("north-", "margin", 2, 8)
        for side in ("south-", "west-", "east-"):
            svg.margins(side, "margin", padding)
        svg.add("thick-center", 4, 4, [])
        svg.margins("thick-", "margin", padding + 3)
    svg.hint("hint-stretch-borders")
    if with_shadow:
        size = cfg["shadow_size"]
        shadow(svg, r, size, cfg["shadow_strength"] / 100, round(size / 8))
    return svg


def controls(cfg):
    r = cfg["control_radius"]
    rim = cfg["rim"] / 100
    files = {}

    svg = Svg()
    pad = 6
    frame(svg, "normal", r, "Text", 0.09, edge=0.07, rim=0.12 * rim)
    frame(svg, "hover", r, "Text", 0.08, edge=0.08)
    frame(svg, "pressed", r, "Highlight", 0.55, edge=0.10)
    frame(svg, "focus", r, "Highlight", 0.0001, edge=0.9, edge_fill="Highlight")
    frame(svg, "toolbutton-hover", r, "Text", 0.11)
    frame(svg, "toolbutton-pressed", r, "Text", 0.19)
    frame(svg, "toolbutton-focus", r, "Highlight", 0.0001, edge=0.9, edge_fill="Highlight")
    frame(svg, "mask-normal", r, "#000000", 1)
    frame(svg, "shadow", r, "#000000", 0.0001)
    svg.newline()
    # Text needs more room at the round ends than above and below.
    for prefix in ("normal", "hover", "pressed", "focus"):
        svg.margins(prefix + "-", "margin", pad, 12)
    for prefix in ("toolbutton-hover", "toolbutton-pressed", "toolbutton-focus"):
        svg.margins(prefix + "-", "margin", pad, 9)
    svg.margins("shadow-", "margin", 0.001)
    svg.hint("hint-stretch-borders")
    files["widgets/button.svg"] = svg

    svg = Svg()
    frame(svg, "base", r, "Text", 0.07, edge=0.12)
    frame(svg, "hover", r, "Text", 0.0001, edge=0.22)
    frame(svg, "focus", r, "Highlight", 0.0001, edge=0.95, edge_fill="Highlight")
    frame(svg, "focusframe", r, "Highlight", 0.0001, edge=0.95, edge_fill="Highlight")
    svg.newline()
    svg.margins("base-", "margin", 6, 12)
    for prefix in ("hover-", "focus-"):
        svg.margins(prefix, "margin", 0.001)
    svg.margins("focusframe-", "margin", 2)
    svg.hint("hint-focus-over-base")
    svg.hint("hint-stretch-borders")
    files["widgets/lineedit.svg"] = svg

    svg = Svg()
    frame(svg, "normal", r, "Text", 0.0001)
    frame(svg, "hover", r, "Text", 0.10)
    frame(svg, "selected", r, "Highlight", 0.32, edge=0.10)
    frame(svg, "selected+hover", r, "Highlight", 0.42, edge=0.12)
    svg.hint("hint-stretch-borders")
    files["widgets/viewitem.svg"] = svg

    svg = Svg()
    frame(svg, "normal", r, "Text", 0.0001)
    frame(svg, "hover", r, "Text", 0.10)
    frame(svg, "pressed", r, "Highlight", 0.38)
    frame(svg, "section", r, "Text", 0.06)
    svg.newline()
    svg.add("separator", 24, 1, [f'<rect width="24" height="1" {attrs("Text", 0.12)}/>'])
    for prefix in ("normal-", "pressed-", "section-"):
        svg.margins(prefix, "margin", 6)
    svg.hint("hint-stretch-borders")
    files["widgets/listitem.svg"] = svg

    svg = Svg()
    frame(svg, "normal", 6, "Text", 0.0001)
    frame(svg, "hover", 6, "Text", 0.13)
    frame(svg, "pressed", 6, "Text", 0.20)
    svg.newline()
    for prefix in ("normal-", "hover-", "pressed-"):
        svg.margins(prefix, "margin", 4, 8)
    svg.hint("hint-stretch-borders")
    files["widgets/menubaritem.svg"] = svg

    # Behind the panel item whose popup is open, and the current tab.
    svg = Svg()
    for prefix in ("north-", "south-", "west-", "east-", ""):
        # "south" fills the whole footer of the app menu.
        tile(svg, prefix + "active-tab", 9, 0, 7 if prefix == "south-" else 3, "Text", 0.20)
        svg.margins(prefix + "active-tab-", "margin", 12, 15)
    svg.hint("hint-stretch-borders")
    files["widgets/tabbar.svg"] = svg

    # Popup headers and footers: no second slab of colour, only a hairline.
    svg = Svg()
    span = 8
    for part, flip in (("header", False), ("footer", True)):
        svg.newline()
        for name in ("topleft", "top", "topright", "left", "center", "right",
                     "bottomleft", "bottom", "bottomright"):
            ruled = name.startswith("top") if flip else name.startswith("bottom")
            y = 0 if flip else span - 1
            svg.add(f"{part}-{name}", span, span,
                    [f'<rect y="{y}" width="{span}" height="1" {attrs("Text", 0.10)}/>'] if ruled else [])
    svg.margins("", "margin", 4)
    svg.hint("hint-stretch-borders")
    files["widgets/plasmoidheading.svg"] = svg
    return files


def tasks(cfg):
    m = dock_metrics(cfg)
    # Round like the dock itself, seen from further inside.
    r = max(2, min(cfg["dock_radius"] - m["gap_across"], 14, m["icon"] // 2))
    rim = cfg["rim"] / 100
    svg = Svg()
    for prefix in ("", "north-", "west-", "east-"):
        gaps = (m["gap_across"], m["gap_along"]) if prefix in ("west-", "east-") else (m["gap_along"], m["gap_across"])
        tile(svg, prefix + "normal", r, *gaps, "Text", 0.09)
        tile(svg, prefix + "minimized", r, *gaps, "Text", 0.04)
        tile(svg, prefix + "hover", r, *gaps, "Text", 0.16, rim=0.10 * rim)
        tile(svg, prefix + "focus", r, *gaps, "Text", 0.20, rim=0.20 * rim)
        tile(svg, prefix + "attention", r, *gaps, "NeutralText", 0.45)
        # The helper widget draws a progress bar on the icon instead.
        tile(svg, prefix + "progress", r, *gaps, "Highlight", 0.0001)
    svg.newline()
    # The task manager makes a task as long as the panel is thick, plus these
    # margins times its "iconSpacing". One pixel lets that setting (see the
    # layout script) give any distance between icons, also a smaller one.
    for prefix in ("", "north-", "west-", "east-"):
        if prefix in ("west-", "east-"):
            svg.margins(prefix + "normal-", "margin", 1, m["pad"], 0.001, m["pad"])
        else:
            svg.margins(prefix + "normal-", "margin", m["pad"], 0.001, m["pad"], 1)
    svg.hint("hint-stretch-borders")
    return svg


def plasma_style(cfg, out, style):
    base = out / "plasma/desktoptheme" / style
    pop, dock = cfg["popup_radius"], cfg["dock_radius"]
    tip = min(pop, 11)
    normal, solid = cfg["opacity"] / 100, max(cfg["opacity"], cfg["solid_opacity"]) / 100
    bar = cfg["bar_opacity"] / 100
    # Buttons in a corner of a popup follow its curve when both arcs share a centre.
    padding = max(6, min(pop - cfg["control_radius"], 14))
    dock_padding = dock_metrics(cfg)["pad"]
    files = {}
    # Plasma picks a folder: none = normal, translucent = panel set to
    # translucent, solid = adaptive panel under a window, opaque = no blur.
    for folder, level, north in (("", normal, bar), ("translucent/", normal, bar),
                                 ("solid/", solid, solid), ("opaque/", 1, 1)):
        # The lower layer of a popup needs to stay readable over busy windows.
        files[folder + "dialogs/background.svg"] = glass_surface(cfg, pop, min(level * 1.12, 1), padding)
        files[folder + "widgets/panel-background.svg"] = glass_surface(
            cfg, dock, level, dock_padding, north=north)
        files[folder + "widgets/tooltip.svg"] = glass_surface(cfg, tip, min(level * 1.25, 1), 6)
        if folder != "opaque/":
            # Desktop widgets share the wallpaper's surface, so KWin cannot blur
            # behind them. They are a little more solid to stay readable.
            files[folder + "widgets/background.svg"] = glass_surface(
                cfg, pop, min(level * 1.05, 1), 14, with_shadow=False)
    files.update(controls(cfg))
    files["widgets/tasks.svg"] = tasks(cfg)
    for name, svg in files.items():
        path = base / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(str(svg), encoding="utf-8")
    write_json(base / "metadata.json", {
        "KPlugin": {"Id": style, "Name": "Moshajar", "Version": VERSION, "License": "GPL-2.0-or-later",
                    "Description": "Clear glass panels and popups that follow the colour scheme",
                    "Authors": AUTHORS, "Category": ""},
        "X-Plasma-API": "5.0"})
    # The blur effect already raises saturation, so the separate contrast pass
    # would only cost GPU time.
    (base / "plasmarc").write_text(
        "[AdaptiveTransparency]\nenabled=true\n\n[BlurBehindEffect]\nenabled=true\n\n"
        "[ContrastEffect]\nenabled=false\n", encoding="utf-8")


# ----------------------------------------------------------- colour scheme

def rgb(value):
    return ",".join(str(int(value[i:i + 2], 16)) for i in (1, 3, 5))


def mix(a, b, t):
    pair = [(int(a[i:i + 2], 16), int(b[i:i + 2], 16)) for i in (1, 3, 5)]
    return "#" + "".join(f"{round(x + (y - x) * t):02x}" for x, y in pair)


def luminance(value):
    parts = [int(value[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    parts = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in parts]
    return 0.2126 * parts[0] + 0.7152 * parts[1] + 0.0722 * parts[2]


def contrast(a, b):
    hi, lo = sorted((luminance(a), luminance(b)), reverse=True)
    return (hi + 0.05) / (lo + 0.05)


def color_scheme(cfg, mode, out):
    c = PALETTE[mode]
    accent = cfg["accent_" + mode.lower()]
    # Text on the accent: white unless near-black is clearly easier to read.
    on_accent = "#ffffff" if contrast(accent, "#ffffff") >= 3 else "#14161f"
    # Links and active text use the accent, nudged until readable on windows.
    link, step = accent, 0
    while contrast(link, c["window"]) < 4.5 and step < 20:
        step += 1
        link = mix(accent, c["text"], step / 20)

    def group(name, bg, alt, fg=None, active=None, dim=None, link_color=None):
        return "\n".join([
            f"[Colors:{name}]", f"BackgroundAlternate={rgb(alt)}", f"BackgroundNormal={rgb(bg)}",
            f"DecorationFocus={rgb(accent)}", f"DecorationHover={rgb(accent)}",
            f"ForegroundActive={rgb(active or link)}", f"ForegroundInactive={rgb(dim or c['dim'])}",
            f"ForegroundLink={rgb(link_color or link)}", f"ForegroundNegative={rgb(c['neg'])}",
            f"ForegroundNeutral={rgb(c['neu'])}", f"ForegroundNormal={rgb(fg or c['text'])}",
            f"ForegroundPositive={rgb(c['pos'])}", f"ForegroundVisited={rgb(c['visited'])}", ""])
    name = f"{STYLE}{mode}"
    parts = [
        "[ColorEffects:Disabled]\nColor=112,116,132\nColorAmount=0\nColorEffect=0\nContrastAmount=0.65\n"
        "ContrastEffect=1\nIntensityAmount=0.1\nIntensityEffect=" + ("0" if mode == "Light" else "2") + "\n",
        "[ColorEffects:Inactive]\nChangeSelectionColor=true\nColor=112,111,110\nColorAmount=0.025\n"
        "ColorEffect=2\nContrastAmount=0.1\nContrastEffect=2\nEnable=false\nIntensityAmount=0\n"
        "IntensityEffect=0\n",
        group("Button", c["button"], c["button_alt"]),
        group("Complementary", c["window"], c["window_alt"]),
        group("Header", c["header"], c["window_alt"]),
        group("Header][Inactive", c["header_inactive"], c["window_alt"]),
        group("Selection", accent, mix(accent, c["window"], 0.35), fg=on_accent, active=on_accent,
              dim=mix(on_accent, accent, 0.25), link_color=on_accent),
        group("Tooltip", c["tooltip"], c["window_alt"]),
        group("View", c["view"], c["view_alt"]),
        group("Window", c["window"], c["window_alt"]),
        f"[General]\nColorScheme={name}\nName=Moshajar {mode}\nshadeSortColumn=true\n",
        "[KDE]\ncontrast=3\n",
        f"[WM]\nactiveBackground={rgb(c['header'])}\nactiveBlend={rgb(c['text'])}\n"
        f"activeForeground={rgb(c['text'])}\ninactiveBackground={rgb(c['header_inactive'])}\n"
        f"inactiveBlend={rgb(c['dim'])}\ninactiveForeground={rgb(c['dim'])}\n",
    ]
    path = out / "color-schemes" / f"{name}.colors"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("\n".join(parts), encoding="utf-8")

    # For System Settings, see native/style/sidebar.cpp.
    clear = []
    for part in parts:
        for section, alpha in (("[Colors:Header", 0), ("[Colors:View]", 0.25)):
            if part.startswith(section):
                part = re.sub(r"^(BackgroundNormal=.*)$", rf"\1,{round(alpha * 255)}", part, flags=re.M)
        clear.append(part)
    path = out / "moshajar" / f"{name}Window.colors"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("\n".join(clear), encoding="utf-8")

    # For Dolphin: one background for toolbar, places and files.
    flat = [part for part in parts if not part.startswith(("[Colors:Header", "[Colors:View]"))]
    flat.append(group("View", c["window"], c["window_alt"]))
    (path.parent / f"{name}Files.colors").write_text("\n".join(flat), encoding="utf-8")


# ------------------------------------------------------------ global theme

def write_json(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=4, ensure_ascii=False) + "\n", encoding="utf-8")


def decoration_keys(cfg):
    if cfg["window_style"] == "breeze":
        keys = {"library": "org.kde.breeze", "theme": "Breeze"}
    else:
        keys = {"library": "org.moshajar.decoration", "theme": "Moshajar"}
    keys["ButtonsOnLeft"], keys["ButtonsOnRight"] = ("XIA", "H") if cfg["buttons"] == "left" else ("M", "HIAX")
    return keys


DOCK_APPS = ("preferred://filemanager,preferred://browser,applications:org.kde.konsole.desktop,"
             "applications:org.kde.kate.desktop,applications:systemsettings.desktop")

# Shared by the layout of the global theme and by live changes to the panels.
PANELS_JS = """// Generated by tools/build.py from moshajar.conf.
const opt = %(options)s;
const TASKS = ["org.kde.plasma.icontasks", "org.moshajar.dock", "org.kde.plasma.taskmanager"];
const HELPER = "org.moshajar.helper";

function configure(widget, settings) {
    for (const group in settings) {
        widget.currentConfigGroup = [group];
        for (const key in settings[group]) {
            widget.writeConfig(key, settings[group][key]);
        }
    }
}

function add(panel, type, settings) {
    if (knownWidgetTypes.indexOf(type) < 0) {
        return null; // not packaged on this system
    }
    const widget = panel.addWidget(type);
    if (widget && settings) {
        configure(widget, settings);
    }
    return widget;
}

const LAUNCHERS = ["org.moshajar.launcher", "org.kde.plasma.kickerdash"];

function launcherType() {
    return LAUNCHERS.find((type, i) => (i > 0 || opt.launcher === "glass") && knownWidgetTypes.indexOf(type) >= 0);
}

function dockType() {
    return opt.magnify && knownWidgetTypes.indexOf("org.moshajar.dock") >= 0 ? "org.moshajar.dock"
                                                                              : "org.kde.plasma.icontasks";
}

function dockSettings() {
    return dockType() === "org.moshajar.dock" ? {zoom: opt.zoom, spacing: opt.spacing}
                                               : {iconSpacing: opt.pitch - opt.dockHeight, fill: false, maxStripes: 1};
}

function addDock(panel, apps) { // apps is null: whatever the task manager has by default
    const settings = dockSettings();
    if (apps !== null) {
        settings.launchers = apps.split(","); // a running task manager needs a list
    }
    return add(panel, dockType(), {General: settings});
}

function helperSettings() {
    return {keepFloating: opt.maximized === "round", exactIcons: true};
}

function addStatus(panel) {
    add(panel, "org.kde.plasma.systemtray");
    add(panel, "org.kde.plasma.digitalclock", {Appearance: {
        showDate: true, dateDisplayFormat: 1, dateFormat: "custom", customDateFormat: "ddd d MMM",
        autoFontAndSize: false, fontFamily: "", fontSize: opt.clockSize, fontWeight: 500}});
}

const menu = {General: {icon: "moshajar-symbolic"}};

function styleDock(panel) {
    if (opt.style !== "taskbar") {
        panel.location = opt.position;
        panel.alignment = "center";
        panel.lengthMode = "fit";
    }
    panel.height = opt.dockHeight;
    panel.floating = opt.style !== "attached";
    panel.hiding = opt.hiding;
}

function createPanels(screen, apps) {
    if (opt.style === "taskbar") {
        const bar = new Panel;
        bar.screen = screen;
        bar.location = "bottom";
        bar.opacity = "translucent";
        styleDock(bar);
        add(bar, "org.kde.plasma.kickoff", menu);
        add(bar, "org.kde.plasma.panelspacer");
        addDock(bar, apps);
        add(bar, "org.kde.plasma.panelspacer");
        addStatus(bar);
        add(bar, HELPER, {General: helperSettings()});
        return;
    }

    const top = new Panel;
    top.screen = screen;
    top.location = "top";
    top.height = opt.barHeight;
    top.floating = false;
    top.opacity = "translucent";
    add(top, "org.kde.plasma.kickoff", menu);
    add(top, "org.kde.plasma.appmenu");
    add(top, "org.kde.plasma.panelspacer");
    addStatus(top);
    add(top, HELPER, {General: {floatPopups: true}});

    const dock = new Panel;
    dock.screen = screen;
    dock.opacity = "translucent";
    styleDock(dock);
    add(dock, launcherType());
    addDock(dock, apps);
    add(dock, "org.kde.plasma.trash");
    add(dock, HELPER, {General: helperSettings()});
}
"""

LAYOUT_JS = """
// Pinned apps by screen, filled in by scripts/carry-over from the old panels.
const pins = {};
// Wallpapers by screen, only with wallpaper = no.
const wallpapers = {};

function pinnedApps(screen) {
    const screens = Object.keys(pins);
    if (screens.length > 0) {
        return pins[screen in pins ? screen : screens[0]];
    }
    return opt.apps.split(",").filter(app => app.indexOf("applications:") !== 0
        || applicationExists(app.slice("applications:".length))).join(",");
}

for (let screen = 0; screen < screenCount; ++screen) {
    createPanels(screen, pinnedApps(screen));
}

for (const desktop of desktops()) {
    const old = wallpapers[desktop.screen];
    desktop.wallpaperPlugin = old ? old.plugin : "org.kde.image";
    for (const [group, settings] of old ? old.settings : []) {
        desktop.currentConfigGroup = ["Wallpaper", old.plugin].concat(group);
        for (const key in settings) {
            desktop.writeConfig(key, settings[key]);
        }
    }
}
"""

# Changes the panels of a running Plasma. Only what differs from "before" is
# touched, so that changes made in Plasma's own edit mode stay.
UPDATE_JS = """
const before = {};
const differs = (...names) => names.some(name => before[name] !== opt[name]);

function firstOf(panel, types) {
    return panel.widgets().find(widget => types.indexOf(widget.type) >= 0) ?? null;
}

function pinsOf(widget) {
    widget.currentConfigGroup = ["General"];
    const apps = String(widget.readConfig("launchers", ""));
    return apps.length > 0 ? apps : null;
}

function helper(panel, settings) {
    const widget = firstOf(panel, [HELPER]);
    if (widget) {
        configure(widget, {General: settings});
        widget.reloadConfig();
    } else {
        add(panel, HELPER, {General: settings});
    }
}

function updateDock(panel, tasks) {
    if (differs("style", "position", "dockHeight", "hiding")) {
        styleDock(panel);
    }
    if (tasks.type !== dockType() && tasks.type !== "org.kde.plasma.taskmanager" && differs("magnify")) {
        const at = tasks.index;
        const apps = pinsOf(tasks);
        tasks.remove();
        addDock(panel, apps).index = at;
    } else if (tasks.type === dockType() && differs("dockHeight", "pitch", "spacing", "zoom")) {
        configure(tasks, {General: dockSettings()});
        tasks.reloadConfig();
    }
    const launcher = firstOf(panel, LAUNCHERS);
    // Also when the setting is the same: Plasma may not have known the launcher before.
    if (launcher && launcher.type !== launcherType()) {
        const at = launcher.index;
        launcher.remove();
        add(panel, launcherType()).index = at;
    }
    helper(panel, helperSettings());
}

// The theme's own logo, unless another icon was chosen in Plasma.
function updateMenu(panel) {
    const widget = firstOf(panel, ["org.kde.plasma.kickoff"]);
    if (widget && differs("logo")) {
        widget.currentConfigGroup = ["General"];
        if (["start-here-kde-symbolic", "start-here-kde"].includes(String(widget.readConfig("icon", "")))) {
            configure(widget, menu);
            widget.reloadConfig();
        }
    }
}

const oldPanels = panels();
const kinds = oldPanels.map(panel => {
    const tasks = firstOf(panel, TASKS);
    const tray = firstOf(panel, ["org.kde.plasma.systemtray"]);
    return tasks ? (tray ? "taskbar" : "dock") : tray && panel.location === "top" ? "bar" : "other";
});
if ((opt.style === "taskbar") !== kinds.includes("taskbar")) {
    // From a menu bar and dock to a taskbar, or back.
    const apps = {};
    oldPanels.forEach((panel, i) => {
        const tasks = firstOf(panel, TASKS);
        if (kinds[i] !== "other" && tasks) {
            apps[panel.screen] = pinsOf(tasks);
        }
    });
    const first = Object.keys(apps)[0];
    for (let screen = 0; screen < screenCount; ++screen) {
        createPanels(screen, screen in apps ? apps[screen] : first !== undefined ? apps[first] : null);
    }
    oldPanels.forEach((panel, i) => {
        if (kinds[i] !== "other") {
            panel.remove();
        }
    });
} else {
    oldPanels.forEach((panel, i) => {
        if (kinds[i] === "bar" || kinds[i] === "taskbar") {
            updateMenu(panel);
        }
        if (kinds[i] === "bar") {
            if (differs("barHeight")) {
                panel.height = opt.barHeight;
            }
            if (!firstOf(panel, [HELPER])) {
                helper(panel, {floatPopups: true});
            }
        } else if (kinds[i] !== "other") {
            updateDock(panel, firstOf(panel, TASKS));
        }
    });
}

// null: leave the wallpaper alone. Otherwise the ones to go back to, by screen.
const wallpapers = null;
for (const desktop of wallpapers ? desktops() : []) {
    const old = wallpapers.screens[desktop.screen];
    desktop.wallpaperPlugin = old ? old.plugin : "org.kde.image";
    for (const [group, settings] of old ? old.settings : [[["General"], {Image: wallpapers.image}]]) {
        desktop.currentConfigGroup = ["Wallpaper", desktop.wallpaperPlugin].concat(group);
        for (const key in settings) {
            desktop.writeConfig(key, settings[key]);
        }
    }
    desktop.reloadConfig();
}
print("moshajar done");
"""


def global_theme(cfg, out, style):
    hiding = {"none": "none", "dodge": "dodgewindows", "auto": "autohide"}[cfg["dock_hiding"]]
    options = {"style": cfg["dock_style"], "position": cfg["dock_position"], "hiding": hiding,
               "magnify": cfg["dock_magnify"], "zoom": cfg["dock_zoom"], "apps": DOCK_APPS,
               "dockHeight": cfg["dock_height"], "barHeight": cfg["bar_height"],
               "spacing": cfg["dock_spacing"], "pitch": dock_metrics(cfg)["pitch"],
               "maximized": cfg["dock_maximized"], "launcher": cfg["dock_launcher"], "logo": 1, "wallpaper": cfg["wallpaper"],
               "clockSize": 10 if cfg["dock_style"] != "taskbar" else 12}
    panels = PANELS_JS % {"options": json.dumps(options, indent=4)}
    write_json(out / "moshajar/panels.json", options)
    (out / "moshajar/panels.js").write_text(panels + UPDATE_JS, encoding="utf-8")
    for mode in PALETTE:
        ident = f"org.moshajar.{mode.lower()}.desktop"
        base = out / "plasma/look-and-feel" / ident
        (base / "contents/layouts").mkdir(parents=True, exist_ok=True)
        write_json(base / "metadata.json", {
            "KPackageStructure": "Plasma/LookAndFeel",
            "KPlugin": {"Id": ident, "Name": f"Moshajar {mode}", "Version": VERSION, "Category": "",
                        "Description": f"Liquid glass desktop, {mode.lower()} variant",
                        "License": "GPL-2.0-or-later", "Authors": AUTHORS},
            "X-KDE-ParentApp": "", "X-Plasma-APIVersion": "2"})
        deco = decoration_keys(cfg)
        groups = {
            "[kdeglobals][KDE]": {"widgetStyle": STYLE if cfg["kde_style"] else "Breeze"},
            "[kdeglobals][General]": {"ColorScheme": f"{STYLE}{mode}"},
            "[kdeglobals][Icons]": {"Theme": "breeze" if mode == "Light" else "breeze-dark"},
            "[plasmarc][Theme]": {"name": style},
            "[kcminputrc][Mouse]": {"cursorTheme": "breeze_cursors" if mode == "Dark" else "Breeze_Light"},
            "[kwinrc][org.kde.kdecoration2]": deco,
        }
        if cfg["wallpaper"]:
            groups["[Wallpaper]"] = {"Image": STYLE}
        (base / "contents/defaults").write_text("\n".join(
            name + "\n" + "".join(f"{k}={v}\n" for k, v in keys.items()) for name, keys in groups.items()),
            encoding="utf-8")
        shutil.copytree(ROOT / "previews" / mode.lower(), base / "contents/previews")
        (base / "contents/layouts/org.kde.plasma.desktop-layout.js").write_text(
            panels + LAYOUT_JS, encoding="utf-8")


def runtime_settings(cfg, out):
    """Settings install.sh writes, one per line: file, group, key, value."""
    rows = []

    def put(file, group, **keys):
        rows.extend((file, group, key, str(value).lower() if isinstance(value, bool) else str(value))
                    for key, value in keys.items())
    put("moshajarrc", "Window", ButtonStyle=cfg["window_style"], TitlebarOpacity=cfg["titlebar_opacity"],
        Radius=cfg["window_radius"], Rim=cfg["rim"], ClearBar=cfg["bar_style"] == "clear", ShadowSize=cfg["shadow_size"],
        ShadowStrength=cfg["shadow_strength"])
    put("moshajarrc", "Controls", Radius=cfg["control_radius"], Sidebar=cfg["floating_sidebar"])
    put("kwinrc", "Effect-moshajar", BlurStrength=cfg["blur"], NoiseStrength=cfg["grain"],
        Refraction=cfg["refraction"], Bezel=cfg["edge_width"], EdgeLight=cfg["edge_light"],
        Dispersion=cfg["dispersion"], Saturation=cfg["saturation"])
    # Used when the compiled effect is not available.
    put("kwinrc", "Effect-blur", BlurStrength=cfg["blur"], NoiseStrength=min(cfg["grain"], 14),
        Saturation=cfg["saturation"])
    put("kwinrc", "org.kde.kdecoration2", BorderSizeAuto=False, BorderSize="None", **decoration_keys(cfg))
    put("kwinrc", "Plugins", magiclampEnabled=cfg["minimize_effect"] == "lamp",
        squashEnabled=cfg["minimize_effect"] == "squash", wobblywindowsEnabled=cfg["wobbly_windows"])
    put("kdeglobals", "KDE", AnimationDurationFactor=n(cfg["animation_length"] / 100))
    put("breezerc", "Style", MenuOpacity=cfg["menu_opacity"])
    (out / "settings.tsv").write_text("".join("\t".join(row) + "\n" for row in rows), encoding="utf-8")


# -------------------------------------------------------------- GTK themes

def title_buttons(cfg, major, idle):
    """Round coloured window buttons for apps that draw their own title bar."""
    if cfg["window_style"] != "lights":
        return ""
    if major == 3:
        button, dot, shrink = "headerbar button.titlebutton:not(.glass)", "", "-gtk-icon-transform: scale(0.6); margin: -2px;"
        css = (f"{button}, {button}:backdrop {{ min-width: 13px; min-height: 13px; padding: 0; margin: 0 4px; "
               "border: none; border-radius: 99px; box-shadow: none; }\n")
    else:
        # GTK 4 stretches the button over the bar, so colour the icon instead.
        button, dot, shrink = "windowcontrols > button", " > image", "-gtk-icon-size: 9px;"
        css = (f"{button} {{ min-width: 13px; min-height: 13px; padding: 0; margin: 0 4px; "
               "background: none; border: none; box-shadow: none; }\n"
               f"{button} > image {{ min-width: 13px; min-height: 13px; margin: 0; border-radius: 99px; }}\n")
    colors = {"close": "#ff5f57", "minimize": "#febc2e", "maximize": "#28c840"}
    css += "".join(f"{button}.{name}{dot} {{ background: {color}; }}\n" for name, color in colors.items())
    css += "".join(f"{button}.{name}:backdrop{dot} {{ background: {idle}; }}\n" for name in colors)
    return css + (f"{button} > image {{ color: transparent; padding: 0; {shrink} }}\n"
                  f"{button}:hover > image {{ color: rgba(0,0,0,0.65); }}\n")


def gtk_css(cfg, mode, major):
    c = PALETTE[mode]
    dark = mode == "Dark"
    accent = cfg["accent_" + mode.lower()]
    ink = "255,255,255" if dark else "20,24,40"
    on_accent = "#ffffff" if contrast(accent, "#ffffff") >= 3 else "#14161f"
    if major == 3:
        base = "resource:///org/gtk/libgtk/theme/Adwaita/gtk-contained" + ("-dark" if dark else "") + ".css"
    else:
        base = "resource:///org/gtk/libgtk/theme/Default/Default-" + mode.lower() + ".css"
    names = {"window": c["window"], "view": c["view"], "text": c["text"], "dim": c["dim"], "bar": c["header"],
             "button": c["button"], "accent": accent, "on_accent": on_accent}
    defines = "".join(f"@define-color glass_{k} {v};\n" for k, v in names.items())
    legacy = "".join(f"@define-color {k} @glass_{v};\n" for k, v in {
        "theme_bg_color": "window", "theme_base_color": "view", "theme_fg_color": "text", "theme_text_color": "text",
        "theme_selected_bg_color": "accent", "theme_selected_fg_color": "on_accent",
        "insensitive_fg_color": "dim"}.items())
    r, wr = cfg["control_radius"], cfg["window_radius"]
    popup = min(cfg["popup_radius"], 16)
    body = f"""
window, .background, .background:backdrop {{ background-color: @glass_window; color: @glass_text; }}
.view, .view text, textview text, textview border, iconview, treeview.view,
.view:backdrop, .view text:backdrop, textview text:backdrop, iconview:backdrop, treeview.view:backdrop,
.view:disabled, textview text:disabled {{ background-color: @glass_view; color: @glass_text; }}

headerbar, .titlebar:not(headerbar) {{
    background: linear-gradient(to bottom, alpha(#fff, {0.05 if dark else 0.55}), alpha(#fff, 0)), @glass_bar;
    color: @glass_text;
    border: none;
    border-bottom: 1px solid rgba({ink},0.10);
    box-shadow: inset 0 1px rgba(255,255,255,{0.12 if dark else 0.8});
    min-height: 38px;
    padding: 0 8px;
}}
headerbar:backdrop {{ background: @glass_window; color: @glass_dim; }}

button, button:backdrop, combobox button {{
    background: rgba({ink},{0.09 if dark else 0.05});
    color: @glass_text;
    border: 1px solid rgba({ink},{0.10 if dark else 0.12});
    border-radius: {r}px;
    box-shadow: inset 0 1px rgba(255,255,255,{0.08 if dark else 0.75});
    text-shadow: none;
    -gtk-icon-shadow: none;
    transition: background-color 160ms ease-out;
}}
button:hover {{ background: rgba({ink},{0.15 if dark else 0.09}); }}
button:active, button:checked, button:checked:backdrop, headerbar button:checked, headerbar button:active,
headerbar stackswitcher button:checked, headerbar button.toggle:checked,
headerbar stackswitcher button:checked:backdrop, headerbar button.toggle:checked:backdrop {{
    background: rgba({ink},{0.24 if dark else 0.17});
    color: @glass_text;
    box-shadow: none;
}}
button:disabled, button:disabled:checked, button:disabled:active, button:disabled:backdrop, headerbar button:disabled {{
    background: rgba({ink},0.03);
    color: alpha(@glass_dim, 0.8);
    box-shadow: none;
}}
button.flat, button.flat:backdrop, headerbar button.flat, spinbutton button, spinbutton button:backdrop,
spinbutton button:disabled {{ background: none; border-color: transparent; box-shadow: none; }}
button.flat:hover, spinbutton button:hover {{ background: rgba({ink},0.10); }}
button.suggested-action {{ background: @glass_accent; color: @glass_on_accent; }}
button.suggested-action:hover {{ background: shade(@glass_accent, 1.08); }}
button.destructive-action {{ background: {c["neg"]}; color: {"#ffffff" if contrast(c["neg"], "#ffffff") >= 3 else "#14161f"}; }}
button.link {{ background: none; border: none; box-shadow: none; }}

entry, entry:backdrop, spinbutton:not(.vertical), spinbutton:not(.vertical):backdrop {{
    background: rgba({ink},{0.07 if dark else 0.04});
    color: @glass_text;
    border: 1px solid rgba({ink},{0.14 if dark else 0.15});
    border-radius: {r}px;
    box-shadow: none;
}}
button.text-button {{ padding: 5px 14px; }}
button.image-button.text-button, button.image-text-button {{ padding: 5px 14px 5px 11px; }}
entry {{ padding: 0 11px; min-height: 32px; }}
entry:disabled, entry:disabled:backdrop, spinbutton:not(.vertical):disabled {{ background: rgba({ink},0.02); color: alpha(@glass_dim, 0.8); }}
spinbutton entry, spinbutton entry:backdrop, spinbutton > text {{ background: none; border: none; }}

menu, .menu, .context-menu, popover.background > contents, popover.background.menu > contents {{
    background-color: {c["tooltip"]};
    color: @glass_text;
    border: 1px solid rgba({ink},0.14);
    border-radius: {popup}px;
    padding: 6px;
}}
menuitem, modelbutton, popover.menu modelbutton {{ border-radius: {max(r - 2, 2)}px; padding: 5px 10px; }}
menuitem:hover, modelbutton:hover, popover.menu modelbutton:hover {{ background: @glass_accent; color: @glass_on_accent; }}
tooltip, tooltip.background {{ background-color: {c["tooltip"]}; color: @glass_text; border-radius: {min(popup, 11)}px; }}
tooltip * {{ color: @glass_text; }}

*:selected, selection, row:selected, treeview.view:selected {{ background-color: @glass_accent; color: @glass_on_accent; }}
switch, switch:backdrop {{ background: rgba({ink},0.18); border: none; border-radius: 99px; box-shadow: none; }}
switch:checked, switch:checked:backdrop {{ background: @glass_accent; }}
switch:disabled {{ background: rgba({ink},0.10); }}
switch slider, switch slider:backdrop, switch:disabled slider {{ background: #ffffff; border: none; border-radius: 99px; box-shadow: 0 1px 3px rgba(0,0,0,0.3); }}
check, radio, check:backdrop, radio:backdrop {{ background: rgba({ink},0.08); border: 1px solid rgba({ink},0.28); box-shadow: none; }}
check {{ border-radius: 5px; }}
check:checked, radio:checked, check:indeterminate, radio:indeterminate,
check:checked:backdrop, radio:checked:backdrop, check:indeterminate:backdrop, radio:indeterminate:backdrop {{ background: @glass_accent; color: @glass_on_accent; border-color: transparent; }}
scale trough, progressbar trough, levelbar trough, scale trough:backdrop, progressbar trough:backdrop,
scale trough:disabled, progressbar trough:disabled {{ background: rgba({ink},0.14); border: none; border-radius: 99px; }}
scale highlight, scale > trough > highlight, progressbar progress, progressbar > trough > progress,
levelbar block.filled, levelbar trough > block.filled {{ background: @glass_accent; border: none; }}
scale highlight, scale > trough > highlight, progressbar progress {{ border-radius: 99px; }}
switch:disabled > slider, scale:disabled slider {{ opacity: 0.5; }}
scale slider, scale slider:backdrop, scale slider:disabled, scale > trough > slider {{ background: #ffffff; border: 1px solid rgba(0,0,0,0.12); border-radius: 99px; box-shadow: 0 1px 3px rgba(0,0,0,0.25); }}
scrollbar, scrollbar trough {{ background: transparent; border: none; }}
scrollbar slider {{ background: rgba({ink},0.32); border-radius: 99px; }}
scrollbar slider:hover {{ background: rgba({ink},0.5); }}
notebook > header, notebook > header:backdrop {{ background: rgba({ink},0.04); border-color: rgba({ink},0.10); }}
notebook > stack:backdrop:not(:only-child), notebook > stack, notebook > stack:not(:only-child) {{ background-color: @glass_view; }}
treeview.view header button, treeview.view header button:backdrop, columnview > header > button {{
    background: @glass_view;
    color: @glass_dim;
    border-color: rgba({ink},0.10);
    border-radius: 0;
    box-shadow: none;
}}
notebook > header tab, notebook > header tab:backdrop {{ background: none; }}
notebook > header tab:checked, notebook > header tab:checked:backdrop {{ color: @glass_text; box-shadow: inset 0 -2px @glass_accent; }}
.sidebar, placessidebar, stacksidebar {{ background-color: {c["window_alt"]}; }}
frame > border, .frame, separator {{ border-color: rgba({ink},0.12); }}
"""
    if major == 3:
        body += f"""
decoration {{ border-radius: {wr}px; }}
.titlebar, headerbar {{ border-radius: {wr}px {wr}px 0 0; }}
.maximized .titlebar, .tiled .titlebar, .maximized headerbar, .tiled headerbar {{ border-radius: 0; }}
menuitem:hover > *, modelbutton:hover > * {{ color: @glass_on_accent; }}
"""
    else:
        body += f"""
window.csd {{ border-radius: {wr}px; }}
window.maximized, window.fullscreen {{ border-radius: 0; }}
"""
    body += title_buttons(cfg, major, f"rgba({ink},0.22)")
    return f'@import url("{base}");\n\n{defines}{legacy}{body}'


def adwaita_css(cfg):
    """libadwaita ignores themes, but reads named colours from user CSS."""
    def block(mode):
        c, accent = PALETTE[mode], cfg["accent_" + mode.lower()]
        on_accent = "#ffffff" if contrast(accent, "#ffffff") >= 3 else "#14161f"
        values = {"accent-bg-color": accent, "accent-fg-color": on_accent, "window-bg-color": c["window"],
                  "window-fg-color": c["text"], "view-bg-color": c["view"], "view-fg-color": c["text"],
                  "headerbar-bg-color": c["header"], "headerbar-fg-color": c["text"],
                  "headerbar-backdrop-color": c["window"], "sidebar-bg-color": c["window_alt"],
                  "sidebar-fg-color": c["text"], "popover-bg-color": c["tooltip"], "popover-fg-color": c["text"],
                  "dialog-bg-color": c["window"], "dialog-fg-color": c["text"]}
        return ":root {\n" + "".join(f"    --{k}: {v};\n" for k, v in values.items()) \
            + f"    --window-radius: {cfg['window_radius']}px;\n}}\n"
    light, dark = block("Light"), block("Dark")
    return f"/* Moshajar */\n{light}@media (prefers-color-scheme: dark) {{\n{dark}}}\n" \
        + title_buttons(cfg, 4, "rgba(128,128,136,0.4)")


def gtk_theme(cfg, out):
    base = out / "themes" / STYLE
    for major in (3, 4):
        folder = base / f"gtk-{major}.0"
        folder.mkdir(parents=True, exist_ok=True)
        # The KDE settings daemon asks GTK for the -dark file with dark schemes.
        (folder / "gtk.css").write_text(gtk_css(cfg, "Light", major), encoding="utf-8")
        (folder / "gtk-dark.css").write_text(gtk_css(cfg, "Dark", major), encoding="utf-8")
    (base / "index.theme").write_text(
        "[Desktop Entry]\nType=X-GNOME-Metatheme\nName=Moshajar\nComment=Liquid glass theme\nEncoding=UTF-8\n\n"
        f"[X-GNOME-Metatheme]\nGtkTheme={STYLE}\nIconTheme=breeze\nCursorTheme=breeze_cursors\n", encoding="utf-8")
    (base / "libadwaita.css").write_text(adwaita_css(cfg), encoding="utf-8")


# -------------------------------------------------------------------- main

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", type=Path, default=ROOT / "moshajar.conf")
    parser.add_argument("--out", type=Path, default=ROOT / "build/share", help="output folder; it is replaced")
    parser.add_argument("--plasma-style", default=STYLE, metavar="NAME",
                        help="folder of the Plasma style; a new name makes a running Plasma load it")
    parser.add_argument("--set", action="append", default=[], metavar="NAME=VALUE", dest="overrides")
    parser.add_argument("--user", type=Path, metavar="FILE", help="saved settings that change those of --config")
    parser.add_argument("--save", action="store_true", help="write the settings to the --user file and stop")
    parser.add_argument("--describe", action="store_true", help="print all settings as JSON and stop")
    parser.add_argument("--get", metavar="NAME", help="print one setting and stop")
    args = parser.parse_args()
    try:
        base, cfg = load_settings(args.config, args.overrides, args.user)
    except (SettingsError, configparser.Error, OSError) as error:
        sys.exit(f"moshajar.conf: {error}")
    if args.get:
        print(as_text(cfg.get(args.get)))
        return
    if args.describe:
        print(json.dumps(describe(args.config, base, cfg)))
        return
    if args.save:
        if not args.user:
            parser.error("--save needs --user")
        save_settings(args.user, base, cfg)
        return

    out = args.out.resolve()
    if out.exists():
        if any(out.iterdir()) and not (out / "settings.tsv").exists():
            sys.exit(f"{out} is not empty and was not made by this script")
        shutil.rmtree(out)
    out.mkdir(parents=True)
    plasma_style(cfg, out, args.plasma_style)
    for mode in PALETTE:
        color_scheme(cfg, mode, out)
    global_theme(cfg, out, args.plasma_style)
    gtk_theme(cfg, out)
    shutil.copytree(ROOT / "plasmoid", out / "plasma/plasmoids/org.moshajar.dock")
    shutil.copytree(ROOT / "helper", out / "plasma/plasmoids/org.moshajar.helper")
    shutil.copytree(ROOT / "launcher", out / "plasma/plasmoids/org.moshajar.launcher")
    shutil.copytree(ROOT / "motion", out / "kwin/effects/moshajar_motion")
    dock_ui = out / "plasma/plasmoids/org.moshajar.dock/contents/ui"
    for name in ("WindowDots.qml", "AppProgress.qml"):
        shutil.copy(ROOT / "helper/contents/ui" / name, dock_ui)
    # Plasma's own task manager knows about badges and progress. Its library is
    # not an importable module, but a qmldir file loads it.
    (dock_ui / "status").mkdir()
    for library in sorted(Path("/usr").glob("lib*/**/qt6/plugins/plasma/applets/org.kde.plasma.taskmanager.so"))[:1]:
        # Qt only takes a library from the same folder, with this prefix.
        (dock_ui / "status/qmldir").write_text(f"module org.moshajar.status\nplugin {library.stem}\n", encoding="utf-8")
        (dock_ui / "status" / f"lib{library.name}").symlink_to(library)
    shutil.copytree(ROOT / "wallpapers", out / "wallpapers", ignore=shutil.ignore_patterns("*.py"))
    for name, folder in (("moshajar", "scalable"), ("moshajar-settings", "scalable"), ("moshajar-symbolic", "symbolic")):
        target = out / "icons/hicolor" / folder / "apps"
        target.mkdir(parents=True, exist_ok=True)
        shutil.copy(ROOT / f"icons/{name}.svg", target)
    runtime_settings(cfg, out)
    print(f"Theme files written to {out}")


if __name__ == "__main__":
    main()
