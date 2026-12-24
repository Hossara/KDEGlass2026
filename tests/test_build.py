#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors
# SPDX-License-Identifier: GPL-2.0-or-later
"""Run with: python3 -m unittest discover tests"""
import configparser
import gzip
import json
import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import build as theme  # noqa: E402


def build(folder, *settings):
    args = [sys.executable, ROOT / "tools/build.py", "--out", folder]
    for setting in settings:
        args += ["--set", setting]
    return subprocess.run(args, capture_output=True, text=True)


class BuildTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.out = Path(temp.name) / "share"

    def check(self, *settings):
        result = build(self.out, *settings)
        self.assertEqual(result.returncode, 0, result.stderr)
        svgs = [*self.out.rglob("*.svg"), *self.out.rglob("*.svgz")]
        self.assertGreater(len(svgs), 10)
        for svg in svgs:
            data = svg.read_bytes()
            ET.fromstring(gzip.decompress(data) if svg.suffix == ".svgz" else data)
        for path in self.out.rglob("*.json"):
            json.loads(path.read_text())

    def test_defaults_and_extremes(self):
        self.check()
        self.check(*(f"{key}={low}" for key, (low, _) in theme.RANGES.items()))
        self.check(*(f"{key}={high}" for key, (_, high) in theme.RANGES.items()))

    def test_every_choice(self):
        for key, values in theme.CHOICES.items():
            for value in values:
                with self.subTest(key=key, value=value):
                    self.check(f"{key}={value}")

    def test_bad_values_are_refused(self):
        for setting in ("opacity=500", "opacity=x", "accent=red", "dock_style=round", "gtk_theme=maybe", "nope=1"):
            with self.subTest(setting):
                self.assertNotEqual(build(self.out, setting).returncode, 0)

    def test_does_not_replace_other_folders(self):
        self.out.mkdir()
        (self.out / "keep").write_text("x")
        self.assertNotEqual(build(self.out).returncode, 0)
        self.assertTrue((self.out / "keep").exists())

    def test_text_is_readable(self):
        self.check()
        for mode in theme.PALETTE:
            cp = configparser.ConfigParser(interpolation=None, strict=False)
            cp.optionxform = str
            cp.read(self.out / f"color-schemes/Glass2026{mode}.colors")
            for group in ("Window", "View", "Button", "Tooltip", "Header"):
                section = cp[f"Colors:{group}"]
                colors = ["#%02x%02x%02x" % tuple(map(int, section[k].split(",")[:3]))
                          for k in ("ForegroundNormal", "BackgroundNormal")]
                with self.subTest(mode=mode, group=group):
                    self.assertGreaterEqual(theme.contrast(*colors), 4.5)


if __name__ == "__main__":
    unittest.main()
