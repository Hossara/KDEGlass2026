# KDE Glass 2026

A liquid glass theme for KDE Plasma 6, in light and dark. Real blur with
refraction at the edges, a soft frosted grain, a slim menu bar and a floating
dock.

![Dark](docs/dark.jpg)
![Light, with the magnifying dock](docs/light.jpg)

What you get:

- a KWin effect that blurs and bends what is behind panels, popups and title bars
- window frames with rounded corners and three button styles
- a Plasma style, light and dark colour schemes and global themes
- three dock layouts, and an optional dock that magnifies icons under the pointer
- matching GTK 3 and GTK 4 themes, and colours for libadwaita apps
- two wallpapers

Icons are KDE's own Breeze icons.

## Install

You need Plasma 6.6 or 6.7 for the liquid glass effect: Ubuntu / Kubuntu 26.04
and 26.10, or Fedora KDE with one of those Plasma versions.

```sh
git clone https://github.com/hossara/kdeglass2026.git
cd kdeglass2026
./install.sh
```

The script installs build packages, compiles the effect and the window frames,
copies the theme and applies it. It asks before it replaces your panels and
keeps a backup of every setting it changes. Log out and in once at the end.

| Option | |
| --- | --- |
| `--light`, `--dark`, `--auto` | variant to apply; auto follows the time of day |
| `--layout`, `--keep-layout` | replace your panels, or keep them, without asking |
| `--set NAME=VALUE` | override one setting |
| `--no-native` | compile nothing: Breeze window frames and KDE's own blur |

`./uninstall.sh` removes everything and restores your old settings and panels.

You can switch between light and dark at any time in **System Settings > Colors
& Themes > Global Theme**.

### After a Plasma upgrade

KWin only loads effects compiled for its exact version, so run `./install.sh
--keep-layout` again after an upgrade. Until then a small check at login turns
on KDE's normal blur and tells you about it, so nothing becomes unreadable.

## Customise

Every setting is explained in [`glass.conf`](glass.conf). Edit it and run
`./install.sh` again, or try something straight away:

```sh
./install.sh --layout --set dock_style=taskbar --set window_style=squares
./install.sh --layout --set dock_magnify=yes --set dock_height=72
./install.sh --keep-layout --set accent=#ff375f --set opacity=30
```

| Setting | Choices |
| --- | --- |
| `dock_style` | `floating`, `attached`, `taskbar` |
| `dock_position` | `bottom`, `left`, `right` |
| `dock_magnify` | `yes`, `no` |
| `window_style` | `lights`, `squares`, `glyphs`, `breeze` |
| `buttons` | `left`, `right` |
| `minimize_effect` | `lamp`, `squash`, `none` |
| `gtk_theme` | `yes`, `no` |

Dock settings need `--layout`, because they rebuild the panels.

Blur, refraction, edge light, colour fringing, saturation and grain can also be
changed live in **System Settings > Window Management > Desktop Effects > Glass
2026**. Running `install.sh` again sets them back to `glass.conf`.

### If you want it lighter on the GPU

The glass is drawn in the same number of passes as KDE's own blur. A lower
`blur` saves passes, `dispersion = 0` saves two texture reads on the edges, and
`animation_length = 0` turns animations off. `--no-native` uses KDE's blur.

## Good to know

- The magnified icons grow inside the dock, not above it, because a Plasma panel
  cannot draw outside its own window. A higher `dock_height` gives them room.
- The magnifying dock has no window previews; Plasma's own dock does.
- Glass appears behind panels, popups, menus and title bars. The inside of app
  windows stays solid so that text is easy to read.
- libadwaita apps take the colours, corner radius and window buttons only.
  Flatpak versions need `flatpak override --user --filesystem=xdg-config/gtk-4.0:ro`.

## Development

```sh
python3 tools/build.py                     # writes the theme to build/share
python3 -m unittest discover tests         # checks the generator
cmake -S native -B build/test -DBUILD_TESTING=ON && cmake --build build/test
ctest --test-dir build/test
```

`native/effect/kwin-6.x` is generated from KWin's blur effect. To support
another KWin version run `native/effect/port.py <kwin source folder>`; it stops
if KWin's code changed in a way it does not know.

## License

GPL-2.0-or-later. The effect is based on KWin's blur effect, see the headers in
`native/effect`. The wallpapers are CC-BY-SA-4.0.
