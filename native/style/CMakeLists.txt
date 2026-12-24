# SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors
# SPDX-License-Identifier: BSD-3-Clause
add_library(glass2026-style MODULE glassstyle.cpp sidebar.cpp)
set_target_properties(glass2026-style PROPERTIES PREFIX "")
target_link_libraries(glass2026-style PRIVATE Qt6::Widgets KF6::ConfigCore KF6::ColorScheme KF6::WindowSystem)
install(TARGETS glass2026-style DESTINATION ${KDE_INSTALL_QTPLUGINDIR}/styles)
