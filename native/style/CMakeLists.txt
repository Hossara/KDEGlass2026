# SPDX-FileCopyrightText: 2026 Moshajar contributors
# SPDX-License-Identifier: BSD-3-Clause
add_library(moshajar-style MODULE glassstyle.cpp sidebar.cpp)
set_target_properties(moshajar-style PROPERTIES PREFIX "")
target_link_libraries(moshajar-style PRIVATE Qt6::Widgets KF6::ConfigCore KF6::ColorScheme)
install(TARGETS moshajar-style DESTINATION ${KDE_INSTALL_QTPLUGINDIR}/styles)
