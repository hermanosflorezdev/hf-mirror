# The Flutter tooling requires that developers have a version of Visual Studio
# installed that includes CMake 3.14 or later. You should not increase this
# version, as doing so will cause the plugin to fail to compile for some
# customers of the plugin.
cmake_minimum_required(VERSION 3.14)

# Project-level configuration.
set(PROJECT_NAME "hf_core")
project(${PROJECT_NAME} LANGUAGES CXX)

# Explicitly opt in to modern CMake behaviors to avoid warnings with recent
# versions of CMake.
cmake_policy(VERSION 3.14...3.25)

# This value is used when generating builds using this plugin, so it must
# not be changed
set(PLUGIN_NAME "hf_core_plugin")

# Any new source files that you add to the plugin should be added here.
list(APPEND PLUGIN_SOURCES
  "adb.cpp"
  "adb.h"
  "control.cpp"
  "control.h"
  "phone_drop.cpp"
  "prefs.cpp"
  "prefs.h"
  "phone_input.cpp"
  "phone_record.cpp"
  "recorder.cpp"
  "recorder.h"
  "video_info.cpp"
  "video_info.h"
  "phone_session.cpp"
  "phone_session.h"
  "phone_ui.cpp"
  "phone_ui.h"
  "latency_meter.cpp"
  "latency_meter.h"
  "hf_core_plugin.cpp"
  "hf_core_plugin.h"
)

# Define the plugin library target. Its name must not be changed (see comment
# on PLUGIN_NAME above).
add_library(${PLUGIN_NAME} SHARED
  "include/hf_core/hf_core_plugin_c_api.h"
  "hf_core_plugin_c_api.cpp"
  ${PLUGIN_SOURCES}
)

# Apply a standard set of build settings that are configured in the
# application-level CMakeLists.txt. This can be removed for plugins that want
# full control over build settings.
apply_standard_settings(${PLUGIN_NAME})

# Symbols are hidden by default to reduce the chance of accidental conflicts
# between plugins. This should not be removed; any symbols that should be
# exported should be explicitly exported with the FLUTTER_PLUGIN_EXPORT macro.
set_target_properties(${PLUGIN_NAME} PROPERTIES
  CXX_VISIBILITY_PRESET hidden)
target_compile_definitions(${PLUGIN_NAME} PRIVATE FLUTTER_PLUGIN_IMPL)

# Source include directories and library dependencies. Add any plugin-specific
# dependencies here.
target_include_directories(${PLUGIN_NAME} INTERFACE
  "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(${PLUGIN_NAME} PRIVATE flutter flutter_wrapper_plugin)
# El plugin se compila a traves de un enlace simbolico: se resuelve su ruta real.
get_filename_component(HERE "${CMAKE_CURRENT_LIST_DIR}" REALPATH)
get_filename_component(TP "${HERE}/../../../third_party" ABSOLUTE)
set(FF "${TP}/ffmpeg/ffmpeg-n8.1.4-win64-lgpl-shared-8.1")
set(PT "${TP}/platform-tools/platform-tools")
target_include_directories(${PLUGIN_NAME} PRIVATE "${FF}/include")
target_link_libraries(${PLUGIN_NAME} PRIVATE "${FF}/lib/avformat.lib" "${FF}/lib/avcodec.lib" "${FF}/lib/avutil.lib" ws2_32 d3d11 dxgi gdiplus dwmapi comctl32 shell32 ole32 advapi32)
target_compile_definitions(${PLUGIN_NAME} PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN _CRT_SECURE_NO_WARNINGS)
target_compile_options(${PLUGIN_NAME} PRIVATE /utf-8 /wd4244 /wd4267)
# Simbolos (.pdb) tambien en Release: no se entregan, pero permiten leer un archivo de fallo.
target_compile_options(${PLUGIN_NAME} PRIVATE $<$<CONFIG:Release>:/Zi>)
target_link_options(${PLUGIN_NAME} PRIVATE $<$<CONFIG:Release>:/DEBUG /OPT:REF /OPT:ICF>)
configure_file("${TP}/scrcpy-server/scrcpy-server-v5.0.1" "${CMAKE_CURRENT_BINARY_DIR}/scrcpy-server" COPYONLY)
file(GLOB FF_DLLS "${FF}/bin/avformat-*.dll" "${FF}/bin/avcodec-*.dll" "${FF}/bin/avutil-*.dll" "${FF}/bin/swresample-*.dll")

# List of absolute paths to libraries that should be bundled with the plugin.
# This list could contain prebuilt libraries, or libraries created by an
# external build triggered from this build file.
set(hf_core_bundled_libraries
  ${FF_DLLS}
  "${PT}/adb.exe" "${PT}/AdbWinApi.dll" "${PT}/AdbWinUsbApi.dll"
  "${CMAKE_CURRENT_BINARY_DIR}/scrcpy-server"
  "${TP}/reloj/hf-reloj.dex"
  PARENT_SCOPE
)

