# SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors
# SPDX-License-Identifier: BSD-3-Clause

find_package(Qt6 REQUIRED COMPONENTS Qml Quick QuickControls2)

add_executable(glass2026-settings main.cpp app.qrc)
target_link_libraries(glass2026-settings PRIVATE Qt6::Widgets Qt6::Qml Qt6::Quick Qt6::QuickControls2)
install(TARGETS glass2026-settings DESTINATION ${KDE_INSTALL_BINDIR})
