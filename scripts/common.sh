# SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors
# SPDX-License-Identifier: GPL-2.0-or-later
# Shared by install.sh and uninstall.sh.
# shellcheck shell=bash disable=SC2034

DATA=${XDG_DATA_HOME:-$HOME/.local/share}
CONFIG=${XDG_CONFIG_HOME:-$HOME/.config}
CACHE=${XDG_CACHE_HOME:-$HOME/.cache}
STATE=${XDG_STATE_HOME:-$HOME/.local/state}/glass2026
LIGHT=org.glass2026.light.desktop
DARK=org.glass2026.dark.desktop

# Folders and files the theme owns below $DATA.
OWNED=(
    plasma/desktoptheme/Glass2026
    "plasma/look-and-feel/$LIGHT"
    "plasma/look-and-feel/$DARK"
    plasma/plasmoids/org.glass2026.dock
    color-schemes/Glass2026Light.colors
    color-schemes/Glass2026Dark.colors
    themes/Glass2026
    wallpapers/Glass2026
)

say() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m==>\033[0m %s\n' "$*" >&2; }
die() { printf '\033[1;31m==>\033[0m %s\n' "$*" >&2; exit 1; }

as_root() {
    if [ "$(id -u)" = 0 ]; then "$@"; else sudo "$@"; fi
}

# True inside a running Plasma session, where changes can be applied at once.
in_plasma() {
    [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] && { [ -n "${WAYLAND_DISPLAY:-}" ] || [ -n "${DISPLAY:-}" ]; } &&
        [ "$(gdbus call --session --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus \
            --method org.freedesktop.DBus.NameHasOwner org.kde.KWin 2>/dev/null)" = "(true,)" ]
}

dbus() { # service path method args...
    gdbus call --session --dest "$1" --object-path "$2" --method "$3" "${@:4}" >/dev/null 2>&1
}

clear_theme_cache() {
    rm -f "$CACHE"/plasma_theme_Glass2026*.kcache "$CACHE"/plasma-svgelements*
}

restart_shell() {
    if systemctl --user --quiet is-active plasma-plasmashell.service 2>/dev/null; then
        systemctl --user restart plasma-plasmashell.service
    else
        warn "Log out and in again to load the new panel style."
    fi
}
