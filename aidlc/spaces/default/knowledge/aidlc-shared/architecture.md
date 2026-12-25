# Architecture

`install.sh` gets the compiled plugins, lets `tools/build.py` write the theme files from `moshajar.conf` and the user's own settings, copies them to the user's home and applies them. It notes every setting it replaces in `~/.local/state/moshajar`, and `uninstall.sh` restores from there.

## Parts

| Path | What it is |
| --- | --- |
| `install.sh`, `uninstall.sh` | install, update, restore |
| `moshajar.conf` | every setting with its default |
| `tools/build.py` | writes the Plasma style, colours, global themes, GTK themes and panels |
| `native/effect` | KWin effect: blur, refraction, edge light, grain (C++ and GLSL) |
| `native/decoration` | window frames (KDecoration3) |
| `native/style` | Qt style on top of Breeze: round buttons and fields, floating sidebar |
| `native/app` | the settings app (Qt Quick) |
| `plasmoid`, `launcher`, `helper` | magnifying dock, app launcher, helper widget |
| `motion` | KWin script effect for window animations |
| `scripts/common.sh` | paths and functions for both scripts, and `OWNED`, the list of installed files |
| `scripts/packages.sh` | package lists, download address, archive names |
| `scripts/carry-over` | keeps pins and wallpaper when the layout is replaced |
| `scripts/update-panels` | changes the running panels in place |
| `scripts/new-name.sh` | moves installs of the old name over |
| `scripts/moshajar-guard` | at login: KDE's blur if KWin was updated |
| `icons`, `previews`, `wallpapers`, `docs` | logo, thumbnails, dunes, README pictures |
| `dev`, `.claude`, `aidlc` | for development only; `install.sh` does not copy them |

KDE decides the languages: its effects, window frames and styles are C++ plugins, its widgets are QML.

## Easy to get wrong

- **KWin loads only effects built for its exact version.** Each series has a generated copy in `native/effect/kwin-6.x`. Change `glass.frag` or `port.py` in `native/effect`, then run `native/effect/port.py <kwin source>` for 6.6, 6.7 and 6.8.
- **A new setting** goes into `moshajar.conf`, the tables in `tools/build.py` (range or choice, and label) and the place that uses it. A setting of the effect also goes into `glass.kcfg`, `glass_config.cpp` and `port.py`.
- **GL textures** are created and freed while drawing, not when settings are read.
- **Plasma loads a style anew only when its name changes**, so two names take turns: `Moshajar` and `MoshajarB`.
- **QtSvg ignores `clipPath`.** Icons that need clipping come out as squares.
- **A Plasma panel cannot draw outside its own window**, so magnified icons grow inside the dock.
- **Kirigami's password and search fields set their own padding.** `QuickFieldPadding` in `native/style/glassstyle.cpp` corrects it. The style is asked for a field's size before it knows the field, so it waits for `controlChanged`.
- **New plugins need a logout**, because running programs keep the old ones.
- **A running KWin has the old plugin files mapped.** Replace them, never overwrite them.
