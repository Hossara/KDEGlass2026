# SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors
# SPDX-License-Identifier: GPL-2.0-or-later
import json
import os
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


def desktop(screen, plugin, **settings):
    lines = "".join(f"{key}={value}\n" for key, value in settings.items())
    return (f"[Containments][5{screen}]\nlastScreen={screen}\nplugin=org.kde.plasma.folder\nwallpaperplugin={plugin}\n\n"
            f"[Containments][5{screen}][Wallpaper][{plugin}][General]\n{lines}\n")


class CarryOverTest(unittest.TestCase):
    def carry(self, name, current, backup=None, wallpaper="yes"):
        with tempfile.TemporaryDirectory() as folder:
            folder = Path(folder)
            (folder / "current").write_text(current)
            if backup is not None:
                (folder / "backup").write_text(backup)
            old = folder / "data/plasma/look-and-feel/old.theme/contents"
            old.mkdir(parents=True)
            (old / "defaults").write_text("[Wallpaper]\nImage=Next\n")
            subprocess.run([sys.executable, ROOT / "tools/build.py", "--out", folder / "share",
                            "--set", f"wallpaper={wallpaper}"], check=True, stdout=subprocess.DEVNULL)
            themes = sorted((folder / "share/plasma/look-and-feel").iterdir())
            self.assertEqual(len(themes), 2)
            keep = ["--wallpaper", "old.theme"] if wallpaper == "no" else []
            subprocess.run([sys.executable, ROOT / "scripts/carry-over", *keep, folder / "current",
                            folder / "backup", *themes], check=True,
                           env={**os.environ, "XDG_DATA_HOME": str(folder / "data")})
            self.defaults = (themes[1] / "contents/defaults").read_text()
            layout = (themes[1] / "contents/layouts/org.kde.plasma.desktop-layout.js").read_text()
            return json.loads(re.search(rf"^const {name} = (.*);$", layout, re.M)[1])

    def pins(self, current, backup=None):
        return self.carry("pins", current, backup)

    def wallpapers(self, current, backup=None):
        return self.carry("wallpapers", current, backup, wallpaper="no")

    def test_wallpaper_is_kept(self):
        self.assertEqual(self.wallpapers(desktop(0, "org.kde.image", Image="file:///a.jpg", FillMode=2)
                                         + desktop(1, "org.kde.color", Color="1,2,3")),
                         {"0": {"plugin": "org.kde.image", "settings": [[["General"], {"Image": "file:///a.jpg", "FillMode": "2"}]]},
                          "1": {"plugin": "org.kde.color", "settings": [[["General"], {"Color": "1,2,3"}]]}})

    def test_default_wallpaper_of_the_old_theme_is_kept(self):
        self.assertEqual(self.wallpapers(desktop(0, "org.kde.image")), {})
        self.assertIn("[Wallpaper]\nImage=Next\n", self.defaults)
        self.assertNotIn("Image=Glass2026", self.defaults)

    def test_wallpaper_replaced_by_an_earlier_install_comes_back(self):
        old = {"0": {"plugin": "org.kde.image", "settings": [[["General"], {"Image": "file:///mine.jpg"}]]}}
        for image in ({}, {"Image": "file:///home/a/.local/share/wallpapers/Glass2026/"}):
            self.assertEqual(self.wallpapers(desktop(0, "org.kde.image", **image),
                                             desktop(0, "org.kde.image", Image="file:///mine.jpg")), old)

    def test_glass_wallpaper(self):
        self.assertEqual(self.carry("wallpapers", desktop(0, "org.kde.image", Image="file:///a.jpg")), {})
        self.assertIn("Image=Glass2026", self.defaults)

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

    def test_apps_added_to_the_old_default_are_kept(self):
        mine = "applications:mine.desktop,applications:chat.desktop"
        added = OLD_DEFAULT.replace("applications:org.kde.konsole", "applications:chat.desktop,applications:org.kde.konsole")
        self.assertEqual(self.pins(panels((0, "org.kde.plasma.icontasks", added + ",applications:new.desktop"),
                                          (1, "org.kde.plasma.icontasks", mine)),
                                   panels((1, "org.kde.plasma.icontasks", mine))),
                         {"0": mine + ",applications:new.desktop", "1": mine})

    def test_pins_of_another_screen_replace_missing_ones(self):
        mine = "applications:mine.desktop"
        self.assertEqual(self.pins(panels((0, "org.kde.plasma.icontasks", OLD_DEFAULT), (1, "org.kde.plasma.icontasks", mine)),
                                   panels((0, "org.kde.plasma.icontasks", None), (1, "org.kde.plasma.icontasks", mine))),
                         {"0": mine, "1": mine})

    def test_pins_chosen_since_then_win(self):
        self.assertEqual(self.pins(panels((0, "org.kde.plasma.icontasks", "applications:new.desktop")),
                                   panels((0, "org.kde.plasma.icontasks", "applications:old.desktop"))),
                         {"0": "applications:new.desktop"})


if __name__ == "__main__":
    unittest.main()
