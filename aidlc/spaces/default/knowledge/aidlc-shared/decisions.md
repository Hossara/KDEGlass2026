# Decisions

A new decision replaces the old line, with its own date. All of these were made by `Hossara`. The dates are those on which a decision was written down; the ones about the product may be a day or two older.

## Name and logo

| Date | Decision |
| --- | --- |
| 2026-12-25 | The name is Moshajar. |
| 2026-12-25 | The logo is a window of four glass panes. The dock uses deeper blues and a thin dark edge, because the pale original could hardly be seen on the light dock. |
| 2026-12-25 | The settings app has the lighter panes on a dark blue tile. The menu bar has a one-colour version, `moshajar-symbolic`. |
| 2026-12-25 | Rejected for the logo: a leaf, coloured glass, a mark with a background and border, line patterns that look like a pinwheel or a hooked cross. |

## Look

| Date | Decision |
| --- | --- |
| 2026-12-25 | The dark theme is dark navy, like the night dunes, and not colourful. |
| 2026-12-25 | The wallpapers are our own dunes, by day and by night, made by `wallpapers/generate.py`. |
| 2026-12-25 | No relief pattern on the desktop glass. It was built, shown and rejected; the idea is only for the logo. |
| 2026-12-25 | The banner shows مشجر in plain bold Vazirmatn. Nastaliq and other decorative fonts were rejected. |
| 2026-12-25 | The icons are KDE's own Breeze icons. |

## Behaviour

| Date | Decision |
| --- | --- |
| 2026-12-25 | An install keeps the pinned apps on every screen. |
| 2026-12-25 | The installer asks new users once whether they want the Moshajar wallpaper. An update never changes the wallpaper. |
| 2026-12-25 | A settings app with a preview. Choices are kept in `~/.config/moshajar.conf` and survive updates. |
| 2026-12-25 | KDE's System Settings fits in: glass buttons and fields, a floating sidebar. |
| 2026-12-25 | The dock shows dots for open windows, a number from five on, and progress for apps that report it. |
| 2026-12-25 | Apps grow out of the dock and shrink into it. This feels immediate: no wait before the icon appears, no slow start with a fast end. |
| 2026-12-25 | The launcher opens at once from the dock, with animation. |
| 2026-12-25 | The dock does not cover full-screen apps. |
| 2026-12-25 | Text in fields keeps at least 11 px from the round ends, also in password prompts. |
| 2026-12-25 | Users do not have to install development packages. Compiling asks first and removes its packages again. |

## Process

Not in place yet: branch protection, tests on pull requests, labels and board.

| Date | Decision |
| --- | --- |
| 2026-12-25 | All work here follows AI-DLC, version 2.12.0, with its files in this repository and without MCP servers. |
| 2026-12-25 | Changes reach `main` by pull request. `main` gets branch protection: no direct push, no force push, no deletion. |
| 2026-12-25 | Two places for records: the private history stays outside git, documents that are fine to be public live here. |
| 2026-12-25 | Tests run by themselves on every pull request. |
| 2026-12-25 | The status of an issue is a `status:` label, and a small workflow copies it to the board. |
| 2026-12-25 | The first piece of work through AI-DLC is the package that `uninstall.sh` leaves behind on Ubuntu. |
