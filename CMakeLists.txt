cmake_minimum_required(VERSION 3.20)
project(HOOPS_Whiteboard LANGUAGES C CXX OBJCXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()

# Location of the HOOPS Visualize SDK (contains include/hps.h and include/hoops_license.h).
# The license header stays in the SDK and is never copied into this repository.
if(NOT DEFINED HOOPS_ROOT OR HOOPS_ROOT STREQUAL "")
  if(DEFINED ENV{HOOPS_ROOT})
    set(HOOPS_ROOT "$ENV{HOOPS_ROOT}")
  else()
    set(HOOPS_ROOT "/Users/heppe/HOOPS/HOOPS_Visualize_2026.9.0")
  endif()
endif()
set(HOOPS_ROOT "${HOOPS_ROOT}" CACHE PATH "HOOPS Visualize SDK root" FORCE)

if(NOT EXISTS "${HOOPS_ROOT}/include/hps.h")
  message(FATAL_ERROR "HOOPS Visualize SDK not found at HOOPS_ROOT=${HOOPS_ROOT}")
endif()
set(HOOPS_BIN "${HOOPS_ROOT}/bin/macos")

add_executable(HOOPS_Whiteboard MACOSX_BUNDLE
  src/main.mm
  src/WhiteboardView.mm
  src/Diagram.cpp
)
target_include_directories(HOOPS_Whiteboard PRIVATE "${HOOPS_ROOT}/include")
target_compile_definitions(HOOPS_Whiteboard PRIVATE HOOPS_FONT_DIR="${HOOPS_ROOT}/fonts")
target_compile_options(HOOPS_Whiteboard PRIVATE -Wall -Wno-unused-parameter -Wno-undef-prefix)
target_link_directories(HOOPS_Whiteboard PRIVATE "${HOOPS_BIN}")
target_link_libraries(HOOPS_Whiteboard PRIVATE
  hps_core hps_sprk
  "-framework Cocoa" "-framework QuartzCore"
)
# Find the HOOPS dylibs (@rpath install names) in the SDK at run time.
set_target_properties(HOOPS_Whiteboard PROPERTIES
  BUILD_RPATH "${HOOPS_BIN}"
  INSTALL_RPATH "${HOOPS_BIN}"
  MACOSX_BUNDLE_GUI_IDENTIFIER "com.heppe.hoops-whiteboard"
  MACOSX_BUNDLE_BUNDLE_NAME "HOOPS Whiteboard"
)
