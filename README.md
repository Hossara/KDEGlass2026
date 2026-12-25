![Moshajar](docs/banner.jpg)

# Moshajar

*Light comes through, details don't.*

A liquid glass theme for KDE Plasma 6, in light and dark. Real blur with
refraction at the edges, a soft frosted grain, a slim menu bar and a floating
dock.

![Dark](docs/dark.jpg)
![Light, with the magnifying dock](docs/light.jpg)

What you get:

- a KWin effect that blurs and bends what is behind panels, popups and title bars
- window frames with rounded corners and three button styles
- a Plasma style, light and dark colour schemes and global themes
- a full-screen app launcher that stays ready in memory, with search as you type,
  and fades and zooms in and out
- three dock layouts, and an optional dock that magnifies icons under the pointer
- dots under a dock icon for its open windows, a number from five on, and a bar
  for downloads of apps that report their progress
- app icons that grow into the dock and shrink away as apps open and close
- matching GTK 3 and GTK 4 themes, and colours for libadwaita apps
- a settings app with a preview
- glass buttons and fields in KDE apps, and a floating sidebar in System Settings
- a wallpaper of dunes, by day and by night

Icons are KDE's own Breeze icons.

Moshajar (مشجر, *mo-sha-jar*) is the Persian name of patterned window glass: it
lets the light in and keeps what is behind it soft. The logo is a window of
such glass.

## Install

You need Plasma 6.6, 6.7 or 6.8 for the liquid glass effect: Ubuntu / Kubuntu 26.04
and 26.10, or Fedora KDE 43 and 44.

```sh
git clone https://github.com/hossara/kdeglass2026.git
cd kdeglass2026
./install.sh
```

The script downloads the effect and window frames ready-made for your system
(about 100 KB), copies the theme and applies it. It asks before it replaces your
panels, keeps the apps you pinned, and backs up every setting it changes. Log
out and in once at the end.

If there is no ready-made build for your KWin version yet, it offers to compile
one. That downloads about 150 MB of development packages, which it removes again
afterwards.

| Option | |
| --- | --- |
| `--light`, `--dark`, `--auto` | variant to apply; auto follows the time of day |
| `--layout`, `--keep-layout` | replace your panels, or keep them, without asking |
| `--set NAME=VALUE` | change one setting and remember it |
| `--reset` | forget all remembered settings |
| `--restore-pins` | rebuild the panels with the apps you had pinned before the theme |
| `--no-native` | no KWin plugins: Breeze window frames and KDE's own blur |
| `--build` | compile the plugins yourself instead of downloading them |
| `--keep-deps` | keep the development packages after compiling |

`./uninstall.sh` removes everything and restores your old settings and panels.

You can switch between light and dark at any time in **System Settings > Colors
& Themes > Global Theme**.

### After a Plasma upgrade

KWin only loads effects compiled for its exact version, so run `./install.sh
--keep-layout` again after an upgrade. Until then a small check at login turns
on KDE's normal blur and tells you about it, so nothing becomes unreadable.

### Keep your own wallpaper

```sh
./install.sh --set wallpaper=no
```

This is remembered for the next time. Add `--layout` to bring back a wallpaper
that an earlier install replaced.

![System Settings](docs/system-settings.jpg)

## Customise

Open **Moshajar Settings** from the application menu. It shows every option
with a small preview, and applies it without a password.

![Settings app](docs/settings.png)

Your choices are saved in `~/.config/moshajar.conf`, so they survive updates,
reinstalls and deleting this folder. `./install.sh --reset` forgets them.

The terminal does the same, and remembers what you set:

```sh
./install.sh --set dock_style=taskbar --set window_style=squares
./install.sh --set dock_magnify=yes --set dock_height=72
./install.sh --set accent=#ff375f --set opacity=30
```

All settings and their defaults are explained in [`moshajar.conf`](moshajar.conf).

| Setting | Choices |
| --- | --- |
| `dock_style` | `floating`, `attached`, `taskbar` |
| `dock_position` | `bottom`, `left`, `right` |
| `dock_magnify` | `yes`, `no` |
| `window_style` | `lights`, `squares`, `glyphs`, `breeze` |
| `buttons` | `left`, `right` |
| `minimize_effect` | `lamp`, `squash`, `none` |
| `bar_style` | `clear`, `frosted` |
| `kde_style` | `yes`, `no` (glass buttons and fields in KDE apps) |
| `floating_sidebar` | `yes`, `no` (floating sidebar in System Settings and Dolphin) |
| `gtk_theme` | `yes`, `no` |
| `wallpaper` | `yes`, `no` (keep the one you have) |

Changes are applied to the running desktop: your panels, widgets and pinned
apps stay. Only switching to or from `taskbar` replaces the panels.

Blur, refraction, edge light, colour fringing, saturation and grain can also be
changed live in **System Settings > Window Management > Desktop Effects >
Moshajar**, but applying the theme again sets them back to your saved settings.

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

The ready-made plugins are built by `.github/workflows/plugins.yml` and published
in the `plugins` release. It runs when `native/` changes and once a day, to catch
new KWin versions.

## License

GPL-2.0-or-later. The effect is based on KWin's blur effect, see the headers in
`native/effect`. The wallpapers are CC-BY-SA-4.0.
