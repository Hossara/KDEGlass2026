#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors
# SPDX-License-Identifier: GPL-2.0-or-later
"""Run with: python3 -m unittest discover tests"""
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import build as theme  # noqa: E402

LAYOUT = "plasma/look-and-feel/org.glass2026.dark.desktop/contents/layouts/org.kde.plasma.desktop-layout.js"


class UpdatePanelsTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.dir = Path(temp.name)
        self.state = self.dir / "panels.json"
        self.sent = self.dir / "sent.js"
        gdbus = self.dir / "bin/gdbus"
        gdbus.parent.mkdir()
        gdbus.write_text(f"#!/bin/sh\nfor last; do :; done\nprintf %s \"$last\" >'{self.sent}'\necho \"$ANSWER\"\n")
        gdbus.chmod(0o755)

    def run_with(self, *settings, flags=(), answer="('glass2026 done',)"):
        self.sent.unlink(missing_ok=True)
        args = [sys.executable, ROOT / "tools/build.py", "--out", self.dir / "share"]
        for setting in settings:
            args += ["--set", setting]
        subprocess.run(args, check=True, capture_output=True)
        env = os.environ | {"PATH": f"{self.dir}/bin:{os.environ['PATH']}", "ANSWER": answer}
        result = subprocess.run([sys.executable, ROOT / "scripts/update-panels", *flags, self.dir / "share/glass2026",
                                 self.state, self.dir / "share" / LAYOUT, "/data"], env=env, capture_output=True, text=True)
        return result.returncode, self.sent.read_text() if self.sent.exists() else None

    @staticmethod
    def constant(script, name):
        line = next(line for line in script.splitlines() if line.startswith(f"const {name} = "))
        return json.loads(line.split(" = ", 1)[1].rstrip(";"))

    def test_only_sends_changes(self):
        self.assertEqual(self.run_with(flags=["--record-only"]), (0, None))
        self.assertEqual(self.run_with(), (0, None))
        code, script = self.run_with(flags=["--check"])
        self.assertEqual(self.constant(script, "before"), json.loads(self.state.read_text()))
        code, script = self.run_with("dock_height=48")
        self.assertEqual(code, 0)
        self.assertEqual(self.constant(script, "before")["dockHeight"], 60)
        self.assertIsNone(self.constant(script, "wallpapers"))
        self.assertEqual(json.loads(self.state.read_text())["dockHeight"], 48)

    def test_wallpaper(self):
        self.run_with(flags=["--record-only"])
        self.assertEqual(self.constant(self.run_with("wallpaper=no")[1], "wallpapers"), {"screens": {}, "image": ""})
        self.assertIn("/data/wallpapers/Glass2026", self.constant(self.run_with()[1], "wallpapers")["image"])

    def test_failure_is_reported_and_not_recorded(self):
        self.assertNotEqual(self.run_with(answer="Error: locked")[0], 0)
        self.assertFalse(self.state.exists())

    def test_dock_sizes(self):
        """Icons never leave the dock, and grow and shrink with it."""
        last = 0
        for height in range(theme.RANGES["dock_height"][0], theme.RANGES["dock_height"][1] + 1):
            for spacing in theme.RANGES["dock_spacing"]:
                m = theme.dock_metrics({"dock_height": height, "dock_spacing": spacing})
                self.assertEqual(m["icon"] + 2 * m["pad"], height)
                self.assertGreater(m["gap_along"], 0)
                self.assertGreaterEqual(m["gap_across"], 3)
            self.assertGreaterEqual(m["icon"], last - 1)
            last = m["icon"]


if __name__ == "__main__":
    unittest.main()
