# Open questions

Real work becomes an issue. This list holds what is undecided or not known.

## Undecided

- A Control Center for the menu bar: nothing was decided or built.
- Which Debian version has Plasma 6.6 or later.

## Not known

- Whether Chrome and Kitty report download progress to the dock.
- How the last update looks on a real graphics card: password prompt, new logo on the light dock, glass.

## Where the code differs from a decision

| What was decided or written | What the code does |
| --- | --- |
| The installer asks new users about the wallpaper. | `wallpaper = yes` is the default in `moshajar.conf`, and it does not ask. |
| `uninstall.sh` undoes everything. | It leaves the package `qml6-module-org-kde-layershell`, which `install.sh` adds on Ubuntu. |
| README: your choices survive reinstalls. | An update keeps them. `uninstall.sh` deletes `~/.config/moshajar.conf`, so they are gone after uninstall and install. |
