# SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors
# SPDX-License-Identifier: GPL-2.0-or-later
import json
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OLD_DEFAULT = ("preferred://filemanager,preferred://browser,applications:org.kde.konsole.desktop,"
               "applications:org.kde.kate.desktop,applications:systemsettings.desktop")


def panels(*docks):
    text = ""
    for number, (screen, plugin, launchers) in enumerate(docks, 1):
        text += (f"[Containments][{number}]\nlastScreen={screen}\nplugin=org.kde.panel\n\n"
                 f"[Containments][{number}][Applets][9]\nplugin={plugin}\n\n"
                 f"[Containments][{number}][Applets][9][Configuration][General]\niconSpacing=1\n")
        if launchers is not None:
            text += f"launchers={launchers}\n"
    return text


class KeepPinsTest(unittest.TestCase):
    def pins(self, current, backup=None):
        with tempfile.TemporaryDirectory() as folder:
            folder = Path(folder)
            (folder / "current").write_text(current)
            if backup is not None:
                (folder / "backup").write_text(backup)
            subprocess.run([sys.executable, ROOT / "tools/build.py", "--out", folder / "share"], check=True,
                           stdout=subprocess.DEVNULL)
            layouts = list((folder / "share").rglob("*-layout.js"))
            self.assertEqual(len(layouts), 2)
            subprocess.run([sys.executable, ROOT / "scripts/keep-pins", folder / "current", folder / "backup",
                            *layouts], check=True)
            return json.loads(re.search(r"^const pins = (.*);$", layouts[1].read_text(), re.M)[1])

    def test_pins_are_kept_for_each_screen(self):
        self.assertEqual(self.pins(panels((0, "org.kde.plasma.icontasks", "applications:a.desktop,applications:b.desktop"),
                                          (1, "org.kde.plasma.taskmanager", r"[abc]\napplications:c.desktop"))),
                         {"0": "applications:a.desktop,applications:b.desktop", "1": "[abc]\napplications:c.desktop"})

    def test_untouched_and_empty_docks(self):
        self.assertEqual(self.pins(panels((0, "org.kde.plasma.icontasks", None), (1, "org.kde.plasma.icontasks", ""))),
                         {"0": None, "1": ""})

    def test_no_dock(self):
        self.assertEqual(self.pins(panels((0, "org.kde.plasma.kickoff", None))), {})

    def test_pins_replaced_by_an_old_installer_come_back(self):
        self.assertEqual(self.pins(panels((0, "org.kde.plasma.icontasks", OLD_DEFAULT), (1, "org.glass2026.dock", OLD_DEFAULT)),
                                   panels((0, "org.kde.plasma.icontasks", "applications:mine.desktop"))),
                         {"0": "applications:mine.desktop", "1": "applications:mine.desktop"})

    def test_pins_chosen_since_then_win(self):
        self.assertEqual(self.pins(panels((0, "org.kde.plasma.icontasks", "applications:new.desktop")),
                                   panels((0, "org.kde.plasma.icontasks", "applications:old.desktop"))),
                         {"0": "applications:new.desktop"})


if __name__ == "__main__":
    unittest.main()
