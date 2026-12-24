# SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors
# SPDX-License-Identifier: BSD-3-Clause

find_package(KWin REQUIRED COMPONENTS kwineffects)
find_package(KF6 REQUIRED COMPONENTS ConfigWidgets KCMUtils WindowSystem)
find_package(KWinDBusInterface CONFIG REQUIRED)
find_package(KDecoration3 REQUIRED)
find_package(epoxy REQUIRED)
find_package(XCB REQUIRED COMPONENTS XCB)

string(REGEX MATCH "^[0-9]+\\.[0-9]+" kwin_series "${KWin_VERSION}")
set(series_dir "${CMAKE_CURRENT_SOURCE_DIR}/kwin-${kwin_series}")
if(NOT EXISTS "${series_dir}/glass.cpp")
    message(FATAL_ERROR "The glass effect does not support KWin ${KWin_VERSION} yet. "
        "See native/effect/port.py, or configure with -DBUILD_EFFECT=OFF.")
endif()
message(STATUS "Building the glass effect for KWin ${KWin_VERSION}")

kconfig_add_kcfg_files(effect_config_SRCS glassconfig.kcfgc)
kcoreaddons_add_plugin(glass2026
    SOURCES "${series_dir}/glass.cpp" "${series_dir}/glass.qrc" main.cpp ${effect_config_SRCS}
    INSTALL_NAMESPACE "kwin/effects/plugins")
target_include_directories(glass2026 PRIVATE "${series_dir}" "${CMAKE_CURRENT_SOURCE_DIR}")
target_link_libraries(glass2026 PRIVATE
    KWin::kwin KF6::ConfigGui KF6::CoreAddons KF6::WindowSystem KDecoration3::KDecoration epoxy::epoxy XCB::XCB)

kconfig_add_kcfg_files(kcm_config_SRCS glassconfig.kcfgc)
qt_add_dbus_interface(kcm_config_SRCS ${KWIN_EFFECTS_INTERFACE} kwineffects_interface)
kcoreaddons_add_plugin(kwin_glass2026_config
    SOURCES glass_config.cpp ${kcm_config_SRCS}
    INSTALL_NAMESPACE "kwin/effects/configs")
target_link_libraries(kwin_glass2026_config PRIVATE
    KWin::kwin Qt6::Widgets Qt6::DBus KF6::ConfigGui KF6::ConfigWidgets KF6::CoreAddons KF6::KCMUtils)
