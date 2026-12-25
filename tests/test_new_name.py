# SPDX-FileCopyrightText: 2026 Moshajar contributors
# SPDX-License-Identifier: GPL-2.0-or-later
"""scripts/new-name.sh moves an installation from the time before the theme was called Moshajar."""
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


class NewName(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.home = Path(temp.name)
        (self.home / "bin").mkdir()
        for tool in ("kreadconfig6", "kwriteconfig6"):
            (self.home / "bin" / tool).write_text("#!/bin/sh\n")
            (self.home / "bin" / tool).chmod(0o755)
        self.write(".config/glass2026.conf", "# Your KDE Glass 2026 settings, see glass.conf for all of them.\n[settings]\nblur = 9\n")
        self.write(".local/state/glass2026/settings",
                   "kwinrc\tEffect-glass2026\tBlur\t<glass2026-unset>\nkdeglobals\tKDE\twidgetStyle\tBreeze\n")
        self.write(".local/state/glass2026/look", "x")

    def write(self, name, text):
        path = self.home / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)

    def read(self, name):
        return (self.home / name).read_text()

    def run_step(self, step):
        env = {"HOME": str(self.home), "PATH": f"{self.home}/bin:{os.environ['PATH']}"}
        subprocess.run(["bash", "-euc", f'. "{ROOT}/scripts/common.sh"; . "{ROOT}/scripts/new-name.sh"; {step}'],
                       env=env, check=True, stdout=subprocess.DEVNULL)

    def test_settings_move(self):
        self.run_step("move_settings")
        self.assertIn("blur = 9", self.read(".config/moshajar.conf"))
        self.assertEqual(self.read(".local/state/moshajar/settings"),
                         "kwinrc\tEffect-moshajar\tBlur\t<moshajar-unset>\nkdeglobals\tKDE\twidgetStyle\tBreeze\n")
        self.assertFalse((self.home / ".local/state/moshajar/look").exists())

    def test_newer_settings_win(self):
        self.write(".config/moshajar.conf", "new")
        self.write(".local/state/moshajar/settings", "new")
        self.run_step("move_settings")
        self.assertEqual(self.read(".config/moshajar.conf"), "new")
        self.assertEqual(self.read(".local/state/moshajar/settings"), "new")

    def test_panels_keep_pins_and_other_paths(self):
        panels = ".config/plasma-org.kde.plasma.desktop-appletsrc"
        self.write(panels, "plugin=org.glass2026.dock\nImage=file:///home/a/.local/share/wallpapers/Glass2026/\n"
                           "launchers=applications:firefox.desktop,applications:org.glass2026.settings.desktop\n"
                           "Image=file:///home/a/KDEGlass2026/cat.jpg\n")
        self.run_step("rename_panels")
        self.assertEqual(self.read(panels), "plugin=org.moshajar.dock\nImage=file:///home/a/.local/share/wallpapers/Moshajar/\n"
                         "launchers=applications:firefox.desktop,applications:org.moshajar.settings.desktop\n"
                         "Image=file:///home/a/KDEGlass2026/cat.jpg\n")

    def test_clean_home_is_left_alone(self):
        with tempfile.TemporaryDirectory() as empty:
            self.home, bin_path = Path(empty), self.home / "bin"
            (self.home / "bin").symlink_to(bin_path)
            self.run_step("move_settings; remove_old_name")
            self.assertEqual([path.name for path in self.home.iterdir()], ["bin"])


if __name__ == "__main__":
    unittest.main()
