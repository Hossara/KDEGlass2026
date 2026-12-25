#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Moshajar contributors
# SPDX-License-Identifier: GPL-2.0-or-later
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/common.sh
. "$ROOT/scripts/common.sh"
# shellcheck source=scripts/packages.sh
. "$ROOT/scripts/packages.sh"
# shellcheck source=scripts/new-name.sh
. "$ROOT/scripts/new-name.sh"

usage() {
    cat <<'EOF'
Usage: ./install.sh [options]

  --dark | --light | --auto   variant to apply; auto follows the time of day
                              (default: the one you have, or dark)
  --layout | --keep-layout    replace your panels with the menu bar and dock, or do not touch
                              them (default: ask the first time, later only adjust them)
  --set NAME=VALUE            change a setting of moshajar.conf and remember it, can be repeated
  --reset                     forget all remembered settings
  --restore-pins              rebuild the panels with the apps you had pinned before the theme
  --settings-only             apply settings only and leave the KWin plugins alone
  --no-native                 no KWin plugins: Breeze window frames and KDE's blur
  --build                     compile the KWin plugins here, even if a ready-made build exists
  --keep-deps                 keep the build packages after compiling
  --no-deps                   compile with what is already installed
  --no-apply                  copy the files only, change no settings
  -h, --help                  show this help

Run it as your normal user. It asks for your password to install the KWin
plugins. ./uninstall.sh puts your old settings back.
EOF
}

mode='' layout=ask reset=no restore_pins=no settings_only=no native=yes build=no deps=ask apply=yes sets=()
while [ $# -gt 0 ]; do
    case $1 in
        --dark|--light|--auto) mode=${1#--} ;;
        --layout) layout=yes ;;
        --keep-layout) layout=no ;;
        --set) [ $# -ge 2 ] || die "--set needs NAME=VALUE"; sets+=(--set "$2"); shift ;;
        --set=*) sets+=(--set "${1#--set=}") ;;
        --reset) reset=yes ;;
        --restore-pins) restore_pins=yes layout=yes ;;
        --settings-only) settings_only=yes ;;
        --no-native) native=no ;;
        --build) build=yes ;;
        --keep-deps) deps=keep ;;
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

[ "$apply" = no ] || move_settings

# Check moshajar.conf before anything is installed.
USER_SETTINGS=$CONFIG/moshajar.conf
[ $reset = no ] || rm -f "$USER_SETTINGS"
build() { python3 "$ROOT/tools/build.py" --user "$USER_SETTINGS" "${sets[@]}" "$@"; }
setting() { build --get "$1"; }
window_style=$(setting window_style) || exit 1
gtk=$(setting gtk_theme)
[ ${#sets[@]} -eq 0 ] || build --save
if [ -z "$mode" ]; then
    mode=dark
    if [ "$(kreadconfig6 --file kdeglobals --group KDE --key LookAndFeelPackage)" = $LIGHT ]; then mode=light; fi
    if [ -e "$STATE/theme" ] && [ "$(kreadconfig6 --file kdeglobals --group KDE --key AutomaticLookAndFeel)" = true ]; then
        mode=auto
    fi
fi

# ------------------------------------------------------------ KWin plugins

try_prebuilt() { # downloads the plugins built by .github/workflows/plugins.yml
    local name
    name=$(plugin_archive) || return 1
    rm -rf "$ROOT/build/prebuilt"
    mkdir -p "$ROOT/build/prebuilt"
    python3 - "$RELEASES/$name" "$ROOT/build/prebuilt.tar.gz" 2>/dev/null <<'EOF' || return 1
import shutil, sys, urllib.request
with urllib.request.urlopen(sys.argv[1], timeout=30) as source, open(sys.argv[2], "wb") as target:
    shutil.copyfileobj(source, target)
EOF
    tar -xzf "$ROOT/build/prebuilt.tar.gz" --no-same-owner -C "$ROOT/build/prebuilt" || return 1
    [ "$(find "$ROOT/build/prebuilt" -type f | grep -cE "$PLUGIN_FILES")" = 5 ]
}

compile() {
    local before='' stage=$ROOT/build/stage log=$ROOT/build/native.log
    mkdir -p "$ROOT/build"
    if [ "$deps" = ask ]; then
        warn "There is no ready-made build for this system, so the effect has to be compiled here."
        warn "That downloads about 150 MB of development packages. They are removed again afterwards."
        deps=yes
        if [ -t 0 ]; then
            read -r -p "Continue? With no, KDE's own blur and window frames are used. [Y/n] " reply
            case $reply in [nN]*) return 1 ;; esac
        fi
    fi
    if [ "$deps" != no ]; then
        before=$(installed_packages)
        say "Installing build packages"
        install_build_packages || warn "Some build packages could not be installed."
    fi
    say "Compiling the glass effect and window frames (about a minute)"
    if "$ROOT/scripts/build-plugins" "$stage" >"$log" 2>&1; then
        have_decoration=yes have_effect=yes
    elif "$ROOT/scripts/build-plugins" "$stage" -DBUILD_EFFECT=OFF >>"$log" 2>&1; then
        have_decoration=yes
        warn "The glass effect did not compile for your KWin version, so KDE's own blur is used."
        warn "Details: $log"
    else
        warn "Nothing could be compiled, so Breeze window frames and KDE's own blur are used."
        warn "Details: $log"
    fi
    if [ "$deps" = yes ]; then
        say "Removing the build packages again"
        remove_new_packages "$before"
    fi
    [ $have_decoration = yes ]
}

install_plugins() { # folder that mirrors /
    local file old=()
    mkdir -p "$STATE"
    # A running KWin has the old files mapped: replace them, never overwrite.
    if [ -s "$STATE/plugins" ]; then
        mapfile -t old < <(grep -E "$PLUGIN_FILES" "$STATE/plugins")
        [ ${#old[@]} -eq 0 ] || as_root rm -f -- "${old[@]}"
    fi
    while read -r file; do
        as_root rm -f -- "$file"
        as_root install -D -m 755 "$1$file" "$file"
        echo "$file"
    done < <(cd "$1" && find . -type f | sed 's/^\.//' | grep -E "$PLUGIN_FILES") >"$STATE/plugins.new"
    mv "$STATE/plugins.new" "$STATE/plugins"
}

have_decoration=no have_effect=no
if [ $settings_only = yes ]; then
    if grep -q 'decoration\.so$' "$STATE/plugins" 2>/dev/null; then have_decoration=yes; fi
    if grep -q '/moshajar\.so$' "$STATE/plugins" 2>/dev/null; then have_effect=yes; fi
elif [ "$native" = yes ]; then
    say "Installing the KWin plugins"
    if [ "$build" = no ] && try_prebuilt; then
        install_plugins "$ROOT/build/prebuilt"
        have_decoration=yes have_effect=yes
    elif compile; then
        install_plugins "$ROOT/build/stage"
    fi
fi
if ! grep -q '/moshajar-style\.so$' "$STATE/plugins" 2>/dev/null || [ "$native" = no ]; then
    sets+=(--set kde_style=no)
fi
if [ $have_decoration = no ] && [ "$window_style" != breeze ]; then
    sets+=(--set window_style=breeze)
fi

# A round dock next to maximised windows needs to tell KWin how much space it takes.
if [ $settings_only = no ] && [ "$deps" != no ] && [ "$(package_system)" = apt ] &&
    ! dpkg-query -W qml6-module-org-kde-layershell >/dev/null 2>&1; then
    say "Installing a small KDE module for the dock"
    as_root apt-get install -y --no-install-recommends qml6-module-org-kde-layershell >/dev/null 2>&1 ||
        warn "It could not be installed, so the dock covers the lowest pixels of maximised windows."
fi

# ------------------------------------------------------------- theme files

say "Building the theme from moshajar.conf"
share=$ROOT/build/share
style=$(kreadconfig6 --file plasmarc --group Theme --key name)
[[ $style == Moshajar* ]] || style=${STYLES[0]}
build --plasma-style "$style" --out "$share" >/dev/null
if ! diff -rq "$share/plasma/desktoptheme/$style" "$DATA/plasma/desktoptheme/$style" >/dev/null 2>&1; then
    if [ -e "$DATA/plasma/desktoptheme/$style" ]; then
        if [ "$style" = "${STYLES[0]}" ]; then style=${STYLES[1]}; else style=${STYLES[0]}; fi
        build --plasma-style "$style" --out "$share" >/dev/null
    fi
    rm -f "$CACHE/plasma_theme_${style}"_v*.kcache
fi
for item in "${OWNED[@]}" "plasma/desktoptheme/$style"; do
    if ! diff -rq "$share/$item" "$DATA/$item" >/dev/null 2>&1; then
        rm -rf "${DATA:?}/$item"
        mkdir -p "$(dirname "$DATA/$item")"
        cp -R "$share/$item" "$DATA/$item"
    fi
done

# The settings app works on its own copy, so this folder can be deleted.
source=$DATA/moshajar/source
if [ $settings_only = no ] && [ "$ROOT" != "$source" ]; then
    rm -rf "$source"
    mkdir -p "$source"
    for item in install.sh uninstall.sh moshajar.conf tools scripts plasmoid helper launcher motion previews wallpapers icons; do
        cp -R "$ROOT/$item" "$source/"
    done
fi
app=$(grep -E '/moshajar-settings$' "$STATE/plugins" 2>/dev/null || true)
if [ -n "$app" ]; then
    mkdir -p "$DATA/applications"
    sed "s|@APP@|$app|" "$ROOT/scripts/org.moshajar.settings.desktop" >"$DATA/applications/org.moshajar.settings.desktop"
fi

if [ "$apply" = no ]; then
    say "Files copied. Choose Moshajar in System Settings > Colors & Themes > Global Theme."
    exit 0
fi

# ---------------------------------------------------------------- settings

mkdir -p "$STATE" "$CONFIG"
touch "$STATE/settings"
MISSING='<moshajar-unset>'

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
kwin_changed=no
while IFS=$'\t' read -r file group key value; do
    put "$file" "$group" "$key" "$value"
done < <(grep -vxFf <(cat "$STATE/applied.tsv" 2>/dev/null) "$share/settings.tsv")
cmp -s "$share/settings.tsv" "$STATE/applied.tsv" || kwin_changed=yes
cp "$share/settings.tsv" "$STATE/applied.tsv"
if [ $have_effect = yes ]; then
    put kwinrc Plugins moshajarEnabled true
    put kwinrc Plugins blurEnabled false
    mkdir -p "$DATA/moshajar" "$CONFIG/autostart"
    install -m 755 "$ROOT/scripts/moshajar-guard" "$DATA/moshajar/guard"
    cat >"$CONFIG/autostart/moshajar-guard.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Moshajar blur check
Exec="$DATA/moshajar/guard"
OnlyShowIn=KDE;
X-KDE-autostart-phase=2
EOF
else
    put kwinrc Plugins moshajarEnabled false
    put kwinrc Plugins blurEnabled true
fi
put kdeglobals KDE DefaultLightLookAndFeel $LIGHT
put kdeglobals KDE DefaultDarkLookAndFeel $DARK
put kdeglobals KDE AutomaticLookAndFeel "$([ "$mode" = auto ] && echo true || echo false)"

# GTK 3 and 4 themes, and the colours of libadwaita apps.
adwaita=$CONFIG/gtk-4.0/moshajar.css
user_css=$CONFIG/gtk-4.0/gtk.css
import='@import url("moshajar.css");'
if [ "$gtk" = yes ]; then
    for version in 3 4; do
        put "gtk-$version.0/settings.ini" Settings gtk-theme-name Moshajar
    done
    mkdir -p "$CONFIG/gtk-4.0"
    cp "$DATA/themes/Moshajar/libadwaita.css" "$adwaita"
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

# Running apps look for new icons after this.
gdbus emit --session --object-path /KIconLoader --signal org.kde.KIconLoader.iconChanged 0 >/dev/null 2>&1 || true
move_panels

if [ "$layout" = ask ] && [ -d "$STATE/panels" ]; then
    layout=update
elif [ "$layout" = ask ]; then
    layout=no
    if [ -t 0 ]; then
        read -r -p "Replace your panels with the Moshajar menu bar and dock? A backup is kept. [y/N] " reply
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
# Keep the pinned apps and, if wanted, the wallpaper.
carry=()
[ "$(setting wallpaper)" = yes ] || carry=(--wallpaper "$(cat "$STATE/theme")")
[ $restore_pins = no ] || carry+=(--restore-pins)
python3 "$ROOT/scripts/carry-over" "${carry[@]}" "$CONFIG/plasma-org.kde.plasma.desktop-appletsrc" \
    "$STATE/panels/plasma-org.kde.plasma.desktop-appletsrc" \
    "$DATA/plasma/look-and-feel/$LIGHT" "$DATA/plasma/look-and-feel/$DARK"

[ $kwin_changed = no ] || dbus org.kde.KWin /KWin org.kde.KWin.reconfigure || true
if [ $have_effect = yes ]; then
    if ! effect_loaded; then
        dbus org.kde.KWin /Effects org.kde.kwin.Effects.unloadEffect blur || true
        dbus org.kde.KWin /Effects org.kde.kwin.Effects.loadEffect moshajar || true
    fi
    if ! effect_loaded; then
        # For example when KWin was upgraded but the old one is still running.
        dbus org.kde.KWin /Effects org.kde.kwin.Effects.loadEffect blur || true
        warn "The running KWin did not accept the glass effect yet. It is tried again at the next login."
    elif [ $kwin_changed = yes ]; then
        dbus org.kde.KWin /Effects org.kde.kwin.Effects.reconfigureEffect moshajar || true
    fi
else
    dbus org.kde.KWin /Effects org.kde.kwin.Effects.unloadEffect moshajar || true
    dbus org.kde.KWin /Effects org.kde.kwin.Effects.loadEffect blur || true
fi

# Plasma does not see newly copied widgets in the first 20 seconds after its start.
if [ "$layout" != no ]; then
    for _ in {1..48}; do
        [[ $(gdbus call --session --dest org.kde.plasmashell --object-path /PlasmaShell \
            --method org.kde.PlasmaShell.evaluateScript 'print(["dock", "helper", "launcher"].every(
                name => knownWidgetTypes.indexOf("org.moshajar." + name) >= 0));' 2>/dev/null) == *false* ]] || break
        sleep 0.5
    done
fi

# The launcher's animation, again in case it changed.
dbus org.kde.KWin /Effects org.kde.kwin.Effects.unloadEffect moshajar_motion || true
dbus org.kde.KWin /Effects org.kde.kwin.Effects.loadEffect moshajar_motion || true

# Applying the global theme reloads a lot, so only do it for new colours and the
# like. The name of the Plasma style does not count, it can be changed alone.
look="$mode $package $(sed "s/name=${STYLES[1]}$/name=${STYLES[0]}/" "$share"/plasma/look-and-feel/*/contents/defaults \
    "$share"/color-schemes/* | cksum)"
if [ "$layout" = yes ] || [ "$look" != "$(cat "$STATE/look" 2>/dev/null)" ]; then
    plasma-apply-lookandfeel -a "$package" "${layout_args[@]}" >/dev/null
    # Applying a theme by hand turns automatic switching off, so set it afterwards.
    if [ "$mode" = auto ]; then
        kwriteconfig6 --notify --file kdeglobals --group KDE --key AutomaticLookAndFeel --type bool true
    fi
    [ "$gtk" = no ] || dbus org.kde.GtkConfig /GtkConfig org.kde.GtkConfig.setGtkTheme Moshajar || true
    echo "$look" >"$STATE/look"
fi
if [ "$(kreadconfig6 --file plasmarc --group Theme --key name)" != "$style" ]; then
    plasma-apply-desktoptheme "$style" >/dev/null
fi

panels=("$share/moshajar" "$STATE/panels.json" \
    "$DATA/plasma/look-and-feel/$DARK/contents/layouts/org.kde.plasma.desktop-layout.js" "$DATA")
if [ "$layout" = update ]; then
    # Plasma may not have known all widgets when the panels were made.
    [ $settings_only = yes ] || panels=(--check "${panels[@]}")
    python3 "$ROOT/scripts/update-panels" "${panels[@]}" ||
        warn "Plasma did not accept the changes to the panels. ./install.sh --layout creates them again."
elif [ "$layout" = yes ]; then
    python3 "$ROOT/scripts/update-panels" --record-only "${panels[@]}"
fi
for item in "${STYLES[@]}"; do # Plasma has moved on to the new one
    [ "$item" = "$style" ] || rm -rf "${DATA:?}/plasma/desktoptheme/$item"
done

remove_old_name

if [ $settings_only = yes ]; then
    say "Done."
else
    say "Done. Log out and in once so that every app and KWin picks up the new theme."
fi
