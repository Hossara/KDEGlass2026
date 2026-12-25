#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors
# SPDX-License-Identifier: GPL-2.0-or-later
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/common.sh
. "$ROOT/scripts/common.sh"

if [ $# -gt 0 ]; then
    echo "Usage: ./uninstall.sh"
    echo "Removes KDE Glass 2026 and restores the settings and panels it replaced."
    [ "$1" = -h ] || [ "$1" = --help ] || exit 1
    exit 0
fi
[ -z "${SUDO_USER:-}" ] || die "Run this as your normal user, not with sudo."

live=no
if in_plasma; then live=yes; fi

if [ $live = yes ] && [ -s "$STATE/theme" ]; then
    say "Switching back to your previous global theme"
    plasma-apply-lookandfeel -a "$(cat "$STATE/theme")" >/dev/null 2>&1 ||
        plasma-apply-lookandfeel -a org.kde.breeze.desktop >/dev/null 2>&1 || true
fi

case $(kreadconfig6 --file plasmarc --group Theme --key name) in
    Glass2026*) kwriteconfig6 --file plasmarc --group Theme --key name --delete ;;
esac

if [ -s "$STATE/settings" ]; then
    say "Restoring your settings"
    gtk=Breeze
    while IFS=$'\t' read -r file group key value; do
        if [ "$value" = '<glass2026-unset>' ]; then
            kwriteconfig6 --file "$file" --group "$group" --key "$key" --delete
        else
            kwriteconfig6 --file "$file" --group "$group" --key "$key" "$value"
            if [ "$key" = gtk-theme-name ]; then gtk=$value; fi
        fi
    done <"$STATE/settings"
    if [ $live = yes ] && grep -q gtk-theme-name "$STATE/settings"; then
        dbus org.kde.GtkConfig /GtkConfig org.kde.GtkConfig.setGtkTheme "$gtk" || true
    fi
fi
rm -rf "$CACHE/glass2026-settings"
rm -f "$CONFIG/glass2026rc" "$CONFIG/glass2026.conf" "$DATA/applications/org.glass2026.settings.desktop" "$CONFIG/autostart/glass2026-guard.desktop" "$CONFIG/gtk-4.0/glass2026.css"
if [ -f "$CONFIG/gtk-4.0/gtk.css" ] && [ ! -L "$CONFIG/gtk-4.0/gtk.css" ]; then
    sed -i '/^@import url("glass2026.css");$/d' "$CONFIG/gtk-4.0/gtk.css"
    [ -s "$CONFIG/gtk-4.0/gtk.css" ] || rm "$CONFIG/gtk-4.0/gtk.css"
fi

if [ $live = yes ]; then
    dbus org.kde.KWin /Effects org.kde.kwin.Effects.unloadEffect glass2026 || true
    dbus org.kde.KWin /Effects org.kde.kwin.Effects.unloadEffect glass2026_motion || true
    dbus org.kde.KWin /KWin org.kde.KWin.reconfigure || true
fi

restore_panels() {
    local file
    for file in plasma-org.kde.plasma.desktop-appletsrc plasmashellrc; do
        # No copy means there was no such file: Plasma then starts with its defaults.
        rm -f "$CONFIG/$file"
        [ ! -e "$STATE/panels/$file" ] || cp "$STATE/panels/$file" "$CONFIG/$file"
    done
}
if [ -d "$STATE/panels" ]; then
    say "Restoring your panels"
    restart_shell restore_panels
fi

for item in "${OWNED[@]}" "${STYLES[@]/#/plasma/desktoptheme/}" glass2026; do
    rm -rf "${DATA:?}/$item"
done
clear_theme_cache

if [ -s "$STATE/plugins" ]; then
    say "Removing the KWin plugins"
    mapfile -t plugins < <(grep -E "$PLUGIN_FILES" "$STATE/plugins")
    [ ${#plugins[@]} -eq 0 ] || as_root rm -f -- "${plugins[@]}"
fi
rm -rf "$STATE"
say "KDE Glass 2026 was removed. Log out and in once to finish."
