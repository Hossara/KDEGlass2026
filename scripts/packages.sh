# SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors
# SPDX-License-Identifier: GPL-2.0-or-later
# Packages and ready-made builds. Used by install.sh and the release workflow.
# shellcheck shell=bash

# shellcheck disable=SC2034
RELEASES=${GLASS_RELEASES:-https://github.com/hossara/kdeglass2026/releases/download/plugins}

package_system() {
    if command -v dnf >/dev/null; then echo dnf
    elif command -v apt-get >/dev/null; then echo apt
    else echo other; fi
}

kwin_version() {
    if [ "$(package_system)" = dnf ]; then
        rpm -q --qf '%{VERSION}\n' kwin | grep -E '^[0-9.]+$'
    else
        dpkg-query -W -f '${Version}\n' kwin-wayland 2>/dev/null | sed -E 's/^[0-9]+://; s/[^0-9.].*//' | grep .
    fi
}

# KWin only loads effects built for its exact version, and a build has to match
# the sources, so the name has all of it.
plugin_archive() {
    local system kwin source
    system=$(. /etc/os-release; echo "${ID:-}${VERSION_ID:-}")
    kwin=$(kwin_version) || return 1
    source=$(cd "$ROOT" && find native -type f -not -path '*/__pycache__/*' | LC_ALL=C sort |
        xargs sha256sum | sha256sum | cut -c1-12)
    echo "glass2026-$system-kwin$kwin-$(uname -m)-$source.tar.gz"
}

install_build_packages() {
    case $(package_system) in
        dnf)
            as_root dnf install -y --setopt=install_weak_deps=False \
                cmake ninja-build gcc-c++ extra-cmake-modules gettext \
                kwin-devel kdecoration-devel qt6-qtdeclarative-devel qt6-qtbase-devel qt6-qtbase-private-devel \
                kf6-kconfig-devel kf6-kcoreaddons-devel kf6-kconfigwidgets-devel kf6-kcmutils-devel \
                kf6-kwindowsystem-devel libepoxy-devel libdrm-devel wayland-devel libxcb-devel \
                libxkbcommon-devel mesa-libEGL-devel mesa-libGL-devel ;;
        apt)
            as_root apt-get update -qq || true
            as_root apt-get install -y --no-install-recommends \
                cmake ninja-build g++ extra-cmake-modules gettext \
                kwin-dev libkdecorations3-dev qt6-base-dev qt6-base-private-dev qt6-declarative-dev \
                libkf6config-dev libkf6coreaddons-dev libkf6configwidgets-dev libkf6kcmutils-dev \
                libkf6windowsystem-dev libepoxy-dev libdrm-dev libwayland-dev libxkbcommon-dev \
                libxcb1-dev libxcb-composite0-dev libxcb-cursor-dev libxcb-damage0-dev \
                libxcb-icccm4-dev libxcb-image0-dev libxcb-keysyms1-dev libxcb-randr0-dev \
                libxcb-render0-dev libxcb-res0-dev libxcb-shape0-dev libxcb-shm0-dev \
                libxcb-sync-dev libxcb-util-dev libxcb-xfixes0-dev libxcb-xinerama0-dev ;;
        *)
            echo "Unknown distribution: install the KWin development packages yourself." >&2
            return 1 ;;
    esac
}

installed_packages() {
    case $(package_system) in
        dnf) rpm -qa --qf '%{NAME}\n' ;;
        apt) dpkg-query -W -f '${db:Status-Abbrev}${Package}\n' | sed -n 's/^ii //p' ;;
    esac | LC_ALL=C sort -u
}

# Removes what was installed since the given list was made. Packages that
# something older now needs, such as an upgraded library, are kept.
remove_new_packages() { # list from installed_packages
    local new=() needed
    mapfile -t new < <(LC_ALL=C comm -13 <(echo "$1") <(installed_packages))
    [ ${#new[@]} -gt 0 ] || return 0
    case $(package_system) in
        dnf)
            while needed=$(LC_ALL=C rpm -e --test "${new[@]}" 2>&1 |
                sed -nE 's/^\s*(.*) is needed by \(installed\) .*/\1/p' | sort -u) && [ -n "$needed" ]; do
                needed=$(while read -r item; do
                    rpm -q --qf '%{NAME}\n' --whatprovides "$item"
                done <<<"$needed" | sort -u)
                mapfile -t new < <(printf '%s\n' "${new[@]}" | grep -vxF "$needed")
                [ ${#new[@]} -gt 0 ] || return 0
            done
            as_root dnf remove -y --no-autoremove "${new[@]}" >/dev/null ;;
        apt)
            if apt-get -s remove "${new[@]}" 2>/dev/null | awk '$1 == "Remv" {print $2}' |
                sed 's/:.*//' | grep -qvxF "$(printf '%s\n' "${new[@]}")"; then
                warn "Other packages need some of them now, so they were kept."
            else
                as_root apt-get remove -y "${new[@]}" >/dev/null
            fi ;;
    esac || warn "The build packages could not be removed."
}
