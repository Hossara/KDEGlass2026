# SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors
# SPDX-License-Identifier: BSD-3-Clause
kcoreaddons_add_plugin(org.glass2026.decoration
    SOURCES glassdecoration.cpp
    INSTALL_NAMESPACE "org.kde.kdecoration3")
target_link_libraries(org.glass2026.decoration PRIVATE
    Qt6::Core Qt6::Gui KF6::ConfigCore KF6::CoreAddons KDecoration3::KDecoration)
