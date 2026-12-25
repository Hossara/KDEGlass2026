# SPDX-FileCopyrightText: 2026 Moshajar contributors
# SPDX-License-Identifier: BSD-3-Clause
kcoreaddons_add_plugin(org.moshajar.decoration
    SOURCES glassdecoration.cpp
    INSTALL_NAMESPACE "org.kde.kdecoration3")
target_link_libraries(org.moshajar.decoration PRIVATE
    Qt6::Core Qt6::Gui KF6::ConfigCore KF6::CoreAddons KDecoration3::KDecoration)
