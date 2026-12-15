cmake_minimum_required(VERSION 3.10)

set(PROJECT_NAME "smart_keyboard_windows")
project(${PROJECT_NAME} LANGUAGES CXX)

set(PLUGIN_NAME "smart_keyboard_windows_plugin")

add_library(${PLUGIN_NAME} SHARED
  "smart_keyboard_windows_plugin.cc"
)

apply_standard_settings(${PLUGIN_NAME})
set_target_properties(${PLUGIN_NAME} PROPERTIES CXX_VISIBILITY_PRESET hidden)
target_compile_definitions(${PLUGIN_NAME} PRIVATE FLUTTER_PLUGIN_IMPL)
target_include_directories(${PLUGIN_NAME} INTERFACE
  "${CMAKE_CURRENT_SOURCE_DIR}/include")

target_link_libraries(${PLUGIN_NAME} PRIVATE flutter)
target_link_libraries(${PLUGIN_NAME} PRIVATE PkgConfig::GTK)

find_package(PkgConfig REQUIRED)
pkg_check_modules(X11 REQUIRED IMPORTED_TARGET x11)
pkg_check_modules(XTST REQUIRED IMPORTED_TARGET xtst)
target_link_libraries(${PLUGIN_NAME} PRIVATE PkgConfig::X11 PkgConfig::XTST)

set(smart_keyboard_windows_bundled_libraries
  ""
  PARENT_SCOPE
)
