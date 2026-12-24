# SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors
# SPDX-License-Identifier: BSD-3-Clause
cmake_minimum_required(VERSION 3.22)
project(glass2026 VERSION 1.0.0 LANGUAGES CXX)

option(BUILD_DECORATION "Build the window decoration" ON)
option(BUILD_EFFECT "Build the KWin glass effect" ON)
option(BUILD_TESTING "Build the unit tests" OFF)

set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
if(NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE Release)
endif()

find_package(ECM 6.0 REQUIRED NO_MODULE)
list(APPEND CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)
include(KDECompilerSettings NO_POLICY_SCOPE)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Gui Widgets DBus)
find_package(KF6 REQUIRED COMPONENTS Config ColorScheme CoreAddons WindowSystem)

if(BUILD_DECORATION)
    find_package(KDecoration3 REQUIRED)
    add_subdirectory(decoration)
endif()
add_subdirectory(app)
add_subdirectory(style)
if(BUILD_EFFECT)
    add_subdirectory(effect)
endif()
if(BUILD_TESTING)
    enable_testing()
    add_subdirectory(tests)
endif()
