# SPDX-FileCopyrightText: 2026 Moshajar contributors
# SPDX-License-Identifier: BSD-3-Clause

find_package(Qt6 REQUIRED COMPONENTS Qml Quick QuickControls2)

add_executable(moshajar-settings main.cpp app.qrc)
target_link_libraries(moshajar-settings PRIVATE Qt6::Widgets Qt6::Qml Qt6::Quick Qt6::QuickControls2)
install(TARGETS moshajar-settings DESTINATION ${KDE_INSTALL_BINDIR})
