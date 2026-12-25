# Testing

## Quick checks

On any Linux computer, from the top folder:

```sh
python3 -m unittest discover tests
shellcheck -x install.sh uninstall.sh scripts/*.sh scripts/build-plugins scripts/moshajar-guard
cmake -S native -B build/test -DBUILD_TESTING=ON && cmake --build build/test && ctest --test-dir build/test
```

The last line needs the development packages in `scripts/packages.sh`. Nothing runs by itself on a pull request yet.

## A real Plasma session

The owner has a test kit that runs KWin and Plasma in a container with virtual screens, installs the theme and takes pictures. It is not in the repository yet. It draws in software, so it says nothing about speed or a real graphics card. Those need the owner's computer.

## Before a release

1. Fresh install on Fedora 44 and Ubuntu 26.04 without `--build`, so that the ready-made plugins are used.
2. Update from the version before: pins on both screens, dock height, wallpaper and settings are unchanged.
3. Light and dark: dock, launcher, menu, title bar, Dolphin, System Settings, Moshajar Settings.
4. `uninstall.sh`: the old panel is back, nothing named moshajar is left, the user's own `gtk.css` is kept.

## Last full check, 2026-12-25

- Clean install with downloaded plugins, update from the old name, and uninstall: fine on Fedora 44 and Ubuntu 26.04.
- Not tested: a real graphics card, the real password prompt (the same field was tested in a small window), and running on Fedora 43 and Ubuntu 26.10, where only the build was checked.
