# SPDX-FileCopyrightText: 2026 Moshajar contributors
# SPDX-License-Identifier: GPL-2.0-or-later
# Shared by install.sh and uninstall.sh.
# shellcheck shell=bash disable=SC2034

DATA=${XDG_DATA_HOME:-$HOME/.local/share}
CONFIG=${XDG_CONFIG_HOME:-$HOME/.config}
CACHE=${XDG_CACHE_HOME:-$HOME/.cache}
STATE=${XDG_STATE_HOME:-$HOME/.local/state}/moshajar
LIGHT=org.moshajar.light.desktop
DARK=org.moshajar.dark.desktop

# The compiled plugins, as listed in CMake's install manifest.
# The second name is the one the theme had before.
PLUGIN_FILES='/((org\.(moshajar|glass2026)\.decoration|moshajar|glass2026|kwin_(moshajar|glass2026)_config|(moshajar|glass2026)-style)\.so|(moshajar|glass2026)-settings)$'

# Folders and files the theme owns below $DATA.
OWNED=(
    "plasma/look-and-feel/$LIGHT"
    "plasma/look-and-feel/$DARK"
    plasma/plasmoids/org.moshajar.dock
    plasma/plasmoids/org.moshajar.helper
    plasma/plasmoids/org.moshajar.launcher
    kwin/effects/moshajar_motion
    color-schemes/MoshajarLight.colors
    color-schemes/MoshajarDark.colors
    themes/Moshajar
    moshajar/MoshajarLightWindow.colors
    moshajar/MoshajarDarkWindow.colors
    moshajar/MoshajarLightFiles.colors
    moshajar/MoshajarDarkFiles.colors
    wallpapers/Moshajar
    icons/hicolor/{16x16,22x22,24x24,32x32,48x48,64x64,128x128,256x256,512x512}/apps/moshajar{,-settings}.png
    icons/hicolor/symbolic/apps/moshajar-symbolic.svg
)

# The Plasma style has two names that take turns: a running Plasma loads a style
# anew only when its name changes.
STYLES=(Moshajar MoshajarB)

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

effect_loaded() {
    [ "$(gdbus call --session --dest org.kde.KWin --object-path /Effects \
        --method org.kde.kwin.Effects.isEffectLoaded moshajar 2>/dev/null)" = "(true,)" ]
}

clear_theme_cache() {
    rm -f "$CACHE"/plasma_theme_Moshajar*.kcache "$CACHE"/plasma-svgelements*
}

shell_uses_systemd() {
    systemctl --user --quiet is-active plasma-plasmashell.service 2>/dev/null
}

# Panels can only be changed on disk while plasmashell is not running, because
# it writes its own copy when it stops. Runs the given command in between.
restart_shell() { # [command...]
    if shell_uses_systemd; then
        systemctl --user stop plasma-plasmashell.service
        "$@"
        systemctl --user start plasma-plasmashell.service
    elif [ "${live:-no}" = yes ] && pgrep -xu "$(id -u)" plasmashell >/dev/null; then
        dbus org.kde.plasmashell /MainApplication org.qtproject.Qt.QCoreApplication.quit || true
        for _ in $(seq 50); do
            pgrep -xu "$(id -u)" plasmashell >/dev/null || break
            sleep 0.1
        done
        "$@"
        setsid plasmashell >/dev/null 2>&1 </dev/null &
    else
        "$@"
    fi
}
