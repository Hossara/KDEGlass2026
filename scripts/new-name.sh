# SPDX-FileCopyrightText: 2026 Moshajar contributors
# SPDX-License-Identifier: GPL-2.0-or-later
# Moshajar was called KDE Glass 2026 before. This moves an installation with the
# old name over, with its settings, backups and panels. Used by install.sh.
# shellcheck shell=bash

OLD_STATE=${XDG_STATE_HOME:-$HOME/.local/state}/glass2026

# First step, before the settings are read. The old theme keeps working.
move_settings() {
    local key value
    if [ -e "$CONFIG/glass2026.conf" ] && [ ! -e "$CONFIG/moshajar.conf" ]; then
        sed 's/KDE Glass 2026/Moshajar/g; s/glass\.conf/moshajar.conf/g' "$CONFIG/glass2026.conf" >"$CONFIG/moshajar.conf"
    fi
    [ -d "$OLD_STATE" ] && [ ! -e "$STATE" ] || return 0
    say "Moving your settings from KDE Glass 2026 to its new name, Moshajar"
    cp -a "$OLD_STATE" "$STATE.new"
    [ ! -e "$STATE.new/settings" ] || sed -i 's/\bGlass2026/Moshajar/g; s/\bglass2026/moshajar/g' "$STATE.new/settings"
    rm -f "$STATE.new/applied.tsv" "$STATE.new/look" # everything has to be applied again
    touch "$STATE.new/old-name"
    mv "$STATE.new" "$STATE"
    for key in LookAndFeelPackage DefaultLightLookAndFeel DefaultDarkLookAndFeel; do
        value=$(kreadconfig6 --file kdeglobals --group KDE --key $key)
        [[ $value != org.glass2026.* ]] || kwriteconfig6 --file kdeglobals --group KDE --key $key "${value/glass2026/moshajar}"
    done
}

rename_panels() {
    local file
    for file in plasma-org.kde.plasma.desktop-appletsrc plasmashellrc; do
        [ ! -e "$CONFIG/$file" ] || sed -i 's/org\.glass2026\./org.moshajar./g; s/\([/=]\)Glass2026\(\/\|$\)/\1Moshajar\2/g' "$CONFIG/$file"
    done
}

# Second step, in a running Plasma and with the new files in place.
move_panels() {
    [ -e "$STATE/old-name" ] || return 0
    say "Moving your panels to the new name"
    dbus org.kde.KWin /Effects org.kde.kwin.Effects.unloadEffect glass2026 || true
    dbus org.kde.KWin /Effects org.kde.kwin.Effects.unloadEffect glass2026_motion || true
    cp "$CONFIG/plasma-org.kde.plasma.desktop-appletsrc" "$STATE/panels-old-name" 2>/dev/null || true
    restart_shell rename_panels
    for _ in {1..60}; do
        dbus org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript 'print(panels().length)' && break
        sleep 0.5
    done
}

# Last step, when nothing uses the old files any more.
remove_old_name() {
    [ -e "$STATE/old-name" ] || return 0
    local key css=$CONFIG/gtk-4.0/gtk.css
    kwriteconfig6 --file kwinrc --group Plugins --key glass2026Enabled --delete
    # shellcheck disable=SC2013
    for key in $(sed -n '/^\[Effect-glass2026\]$/,/^\[/s/^\([A-Za-z]*\)=.*/\1/p' "$CONFIG/kwinrc" 2>/dev/null); do
        kwriteconfig6 --file kwinrc --group Effect-glass2026 --key "$key" --delete
    done
    if [ -f "$css" ] && [ ! -L "$css" ]; then
        sed -i '/^@import url("glass2026.css");$/d' "$css"
        [ -s "$css" ] || rm "$css"
    fi
    rm -rf "$DATA"/plasma/look-and-feel/org.glass2026.{light,dark}.desktop \
        "$DATA"/plasma/plasmoids/org.glass2026.{dock,helper,launcher} "$DATA"/plasma/desktoptheme/Glass2026{,B} \
        "$DATA/kwin/effects/glass2026_motion" "$DATA"/color-schemes/Glass2026{Light,Dark}.colors \
        "$DATA/themes/Glass2026" "$DATA/wallpapers/Glass2026" "$DATA/glass2026" "$CACHE/glass2026-settings"
    rm -f "$DATA/applications/org.glass2026.settings.desktop" "$CONFIG/autostart/glass2026-guard.desktop" \
        "$CONFIG/gtk-4.0/glass2026.css" "$CONFIG/glass2026rc" "$CONFIG/glass2026.conf" "$CACHE"/plasma_theme_Glass2026*.kcache
    rm -rf "$OLD_STATE"
    rm -f "$STATE/old-name" "$STATE/panels-old-name"
}
