# Flutter plugin entry point.
#
# FastelCore lives in `engine/` at the repository root; this file only adapts it
# to the Flutter plugin layout so the same sources serve the app (FFI), the
# host CLI and the desktop bundles. Do not add sources here.

cmake_minimum_required(VERSION 3.20)

project(fastel_core_library VERSION 0.1.0 LANGUAGES C CXX)

get_filename_component(FASTEL_ENGINE_DIR
    "${CMAKE_CURRENT_SOURCE_DIR}/../../../engine" ABSOLUTE)

if(NOT EXISTS "${FASTEL_ENGINE_DIR}/CMakeLists.txt")
    message(FATAL_ERROR "FastelCore engine sources missing at ${FASTEL_ENGINE_DIR}")
endif()

set(FASTEL_BUILD_CLI OFF CACHE BOOL "" FORCE)
add_subdirectory("${FASTEL_ENGINE_DIR}" "${CMAKE_CURRENT_BINARY_DIR}/fastel_engine")
