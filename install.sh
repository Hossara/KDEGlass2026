#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors
# SPDX-License-Identifier: GPL-2.0-or-later
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/common.sh
. "$ROOT/scripts/common.sh"

usage() {
    cat <<'EOF'
Usage: ./install.sh [options]

  --dark | --light | --auto   variant to apply; auto follows the time of day (default: dark)
  --layout | --keep-layout    replace your panels with the menu bar and dock, or keep them
                              (default: ask)
  --set NAME=VALUE            override a setting from glass.conf, can be repeated
  --no-native                 do not compile anything: Breeze window frames and KDE's blur
  --no-deps                   do not install build packages
  --no-apply                  copy the files only, change no settings
  -h, --help                  show this help

Run it as your normal user. It asks for your password to install build packages
and the compiled KWin plugins. ./uninstall.sh puts your old settings back.
EOF
}

mode=dark layout=ask native=yes deps=yes apply=yes sets=()
while [ $# -gt 0 ]; do
    case $1 in
        --dark|--light|--auto) mode=${1#--} ;;
        --layout) layout=yes ;;
        --keep-layout) layout=no ;;
        --set) [ $# -ge 2 ] || die "--set needs NAME=VALUE"; sets+=(--set "$2"); shift ;;
        --set=*) sets+=(--set "${1#--set=}") ;;
        --no-native) native=no ;;
        --no-deps) deps=no ;;
        --no-apply) apply=no ;;
        -h|--help) usage; exit 0 ;;
        *) usage >&2; die "Unknown option: $1" ;;
    esac
    shift
done

[ -z "${SUDO_USER:-}" ] || die "Run this as your normal user, not with sudo."
command -v python3 >/dev/null || die "python3 is required."
command -v kwriteconfig6 >/dev/null || die "KDE Plasma 6 was not found."

# Check glass.conf before anything is installed.
setting() { python3 "$ROOT/tools/build.py" "${sets[@]}" --get "$1"; }
window_style=$(setting window_style) || exit 1
gtk=$(setting gtk_theme)

# ---------------------------------------------------------------- packages

install_packages() {
    local id
    id=$(. /etc/os-release; echo " ${ID:-} ${ID_LIKE:-} ")
    case $id in
        *" fedora "*)
            as_root dnf install -y cmake ninja-build gcc-c++ extra-cmake-modules gettext \
                kwin-devel kdecoration-devel qt6-qtbase-devel qt6-qtbase-private-devel \
                kf6-kconfig-devel kf6-kcoreaddons-devel kf6-kconfigwidgets-devel kf6-kcmutils-devel \
                kf6-kwindowsystem-devel libepoxy-devel libdrm-devel wayland-devel libxcb-devel \
                libxkbcommon-devel mesa-libEGL-devel mesa-libGL-devel ;;
        *" ubuntu "*|*" debian "*)
            as_root apt-get update -qq || true
            as_root apt-get install -y cmake ninja-build g++ extra-cmake-modules gettext \
                kwin-dev libkdecorations3-dev qt6-base-dev qt6-base-private-dev \
                libkf6config-dev libkf6coreaddons-dev libkf6configwidgets-dev libkf6kcmutils-dev \
                libkf6windowsystem-dev libepoxy-dev libdrm-dev libwayland-dev libxkbcommon-dev \
                libxcb1-dev libxcb-composite0-dev libxcb-cursor-dev libxcb-damage0-dev \
                libxcb-icccm4-dev libxcb-image0-dev libxcb-keysyms1-dev libxcb-randr0-dev \
                libxcb-render0-dev libxcb-res0-dev libxcb-shape0-dev libxcb-shm0-dev \
                libxcb-sync-dev libxcb-util-dev libxcb-xfixes0-dev libxcb-xinerama0-dev ;;
        *) warn "Unknown distribution: install the KWin development packages yourself if the build fails." ;;
    esac
}

have_decoration=no have_effect=no
if [ "$native" = yes ]; then
    if [ "$deps" = yes ]; then
        say "Installing build packages"
        install_packages || warn "Some build packages could not be installed."
    fi
    builddir=$ROOT/build/native
    log=$ROOT/build/native.log
    mkdir -p "$ROOT/build"
    build_native() { # -D options...
        rm -rf "$builddir"
        cmake -S "$ROOT/native" -B "$builddir" -G Ninja -DCMAKE_BUILD_TYPE=Release \
            -DCMAKE_INSTALL_PREFIX=/usr -DKDE_INSTALL_USE_QT_SYS_PATHS=ON "$@" &&
            cmake --build "$builddir"
    }
    say "Compiling the glass effect and window frames (about a minute)"
    if build_native >"$log" 2>&1; then
        have_decoration=yes have_effect=yes
    elif build_native -DBUILD_EFFECT=OFF >>"$log" 2>&1; then
        have_decoration=yes
        warn "The glass effect did not compile for your KWin version, so KDE's own blur is used."
        warn "Details: $log"
    else
        warn "Nothing could be compiled, so Breeze window frames and KDE's own blur are used."
        warn "Details: $log"
    fi
    if [ $have_decoration = yes ]; then
        say "Installing the KWin plugins"
        mkdir -p "$STATE"
        # A running KWin has the old files mapped: replace them, never overwrite.
        if [ -s "$STATE/plugins" ]; then
            mapfile -t old < <(grep -E "$PLUGIN_FILES" "$STATE/plugins")
            [ ${#old[@]} -eq 0 ] || as_root rm -f -- "${old[@]}"
        fi
        as_root cmake --install "$builddir" >/dev/null
        # Kept for uninstall.sh; older entries stay in case the paths changed.
        { cat "$STATE/plugins" 2>/dev/null || true; cat "$builddir/install_manifest.txt"; echo; } |
            sed '/^$/d' | sort -u >"$STATE/plugins.new"
        mv "$STATE/plugins.new" "$STATE/plugins"
    fi
fi
if [ $have_decoration = no ] && [ "$window_style" != breeze ]; then
    sets+=(--set window_style=breeze)
fi

# ------------------------------------------------------------- theme files

say "Building the theme from glass.conf"
python3 "$ROOT/tools/build.py" "${sets[@]}" --out "$ROOT/build/share" >/dev/null
for item in "${OWNED[@]}"; do
    rm -rf "${DATA:?}/$item"
    mkdir -p "$(dirname "$DATA/$item")"
    cp -R "$ROOT/build/share/$item" "$DATA/$item"
done
clear_theme_cache

if [ "$apply" = no ]; then
    say "Files copied. Choose Glass 2026 in System Settings > Colors & Themes > Global Theme."
    exit 0
fi

# ---------------------------------------------------------------- settings

mkdir -p "$STATE" "$CONFIG"
touch "$STATE/settings"
MISSING='<glass2026-unset>'

put() { # file group key value; remembers the first value it replaces
    if ! grep -qxF "$1"$'\t'"$2"$'\t'"$3" <(cut -f1-3 "$STATE/settings"); then
        printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" \
            "$(kreadconfig6 --file "$1" --group "$2" --key "$3" --default "$MISSING")" >>"$STATE/settings"
    fi
    kwriteconfig6 --file "$1" --group "$2" --key "$3" "$4"
}

say "Applying settings"
if [ ! -e "$STATE/theme" ]; then
    kreadconfig6 --file kdeglobals --group KDE --key LookAndFeelPackage \
        --default org.kde.breeze.desktop >"$STATE/theme"
fi
while IFS=$'\t' read -r file group key value; do
    put "$file" "$group" "$key" "$value"
done <"$ROOT/build/share/settings.tsv"
if [ $have_effect = yes ]; then
    put kwinrc Plugins glass2026Enabled true
    put kwinrc Plugins blurEnabled false
    mkdir -p "$DATA/glass2026" "$CONFIG/autostart"
    install -m 755 "$ROOT/scripts/glass2026-guard" "$DATA/glass2026/guard"
    cat >"$CONFIG/autostart/glass2026-guard.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Glass 2026 blur check
Exec="$DATA/glass2026/guard"
OnlyShowIn=KDE;
X-KDE-autostart-phase=2
EOF
else
    put kwinrc Plugins glass2026Enabled false
    put kwinrc Plugins blurEnabled true
fi
put kdeglobals KDE DefaultLightLookAndFeel $LIGHT
put kdeglobals KDE DefaultDarkLookAndFeel $DARK
put kdeglobals KDE AutomaticLookAndFeel "$([ "$mode" = auto ] && echo true || echo false)"

# GTK 3 and 4 themes, and the colours of libadwaita apps.
adwaita=$CONFIG/gtk-4.0/glass2026.css
user_css=$CONFIG/gtk-4.0/gtk.css
import='@import url("glass2026.css");'
if [ "$gtk" = yes ]; then
    for version in 3 4; do
        put "gtk-$version.0/settings.ini" Settings gtk-theme-name Glass2026
    done
    mkdir -p "$CONFIG/gtk-4.0"
    cp "$DATA/themes/Glass2026/libadwaita.css" "$adwaita"
    if [ -L "$user_css" ]; then
        warn "$user_css is a link to another theme, so libadwaita apps keep that one."
    elif ! grep -qxF "$import" "$user_css" 2>/dev/null; then
        { echo "$import"; cat "$user_css" 2>/dev/null || true; } >"$user_css.new"
        mv "$user_css.new" "$user_css"
    fi
fi

if [ "$mode" = auto ]; then
    hour=$(date +%-H)
    if [ "$hour" -ge 7 ] && [ "$hour" -lt 19 ]; then package=$LIGHT; else package=$DARK; fi
elif [ "$mode" = light ]; then package=$LIGHT; else package=$DARK; fi

live=no
if in_plasma; then live=yes; fi
if [ $live = no ]; then
    warn "Plasma is not running here. Log in to Plasma and run this script again to finish."
    exit 0
fi

if [ "$layout" = ask ]; then
    layout=no
    if [ -t 0 ]; then
        read -r -p "Replace your panels with the Glass menu bar and dock? A backup is kept. [y/N] " reply
        case $reply in [yY]*) layout=yes ;; esac
    else
        warn "Panels were left alone. Run again with --layout to replace them."
    fi
fi
layout_args=()
if [ "$layout" = yes ]; then
    if [ ! -d "$STATE/panels" ]; then
        mkdir -p "$STATE/panels"
        for file in plasma-org.kde.plasma.desktop-appletsrc plasmashellrc; do
            [ ! -e "$CONFIG/$file" ] || cp "$CONFIG/$file" "$STATE/panels/"
        done
    fi
    layout_args=(--resetLayout)
fi

dbus org.kde.KWin /KWin org.kde.KWin.reconfigure || true
if [ $have_effect = yes ]; then
    # Unload first: a rebuilt plugin is only read from disk by a fresh KWin.
    dbus org.kde.KWin /Effects org.kde.kwin.Effects.unloadEffect blur || true
    dbus org.kde.KWin /Effects org.kde.kwin.Effects.loadEffect glass2026 || true
    dbus org.kde.KWin /Effects org.kde.kwin.Effects.reconfigureEffect glass2026 || true
else
    dbus org.kde.KWin /Effects org.kde.kwin.Effects.unloadEffect glass2026 || true
    dbus org.kde.KWin /Effects org.kde.kwin.Effects.loadEffect blur || true
fi
plasma-apply-lookandfeel -a "$package" "${layout_args[@]}" >/dev/null
# Applying a theme by hand turns automatic switching off, so set it afterwards.
if [ "$mode" = auto ]; then
    kwriteconfig6 --notify --file kdeglobals --group KDE --key AutomaticLookAndFeel --type bool true
fi
[ "$gtk" = no ] || dbus org.kde.GtkConfig /GtkConfig org.kde.GtkConfig.setGtkTheme Glass2026 || true
[ "$layout" = yes ] || restart_shell true

say "Done. Log out and in once so that every app and KWin picks up the new theme."
