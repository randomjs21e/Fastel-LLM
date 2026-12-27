# FastelCore build root.
#
# Used in three ways:
#   1. standalone: `cmake -S engine -B build/engine` -> libfastel_core + fastel_cli
#   2. embedded:   `add_subdirectory(engine)` from a plugin/app build
#   3. Flutter:    packages/fastel_core/src/CMakeLists.txt includes this file
#
# The Flutter toolchain passes its own toolchain file (NDK/Xcode/MSVC), so the
# same file produces Android .so, Windows .dll, macOS .dylib and Linux .so.

cmake_minimum_required(VERSION 3.20)

if(CMAKE_SOURCE_DIR STREQUAL CMAKE_CURRENT_SOURCE_DIR)
    project(fastel_engine VERSION 0.1.0 LANGUAGES C CXX)
    set(FASTEL_STANDALONE ON)
else()
    set(FASTEL_STANDALONE OFF)
endif()

option(FASTEL_BUILD_CLI "Build the fastel_cli harness" ${FASTEL_STANDALONE})
option(FASTEL_BUILD_SHARED "Build fastel_core as a shared library" ON)
option(FASTEL_LLAMA_ACCELERATE "Build ggml with host-specific CPU tuning" ON)
option(FASTEL_LLAMA_VULKAN "Build ggml with the Vulkan backend" OFF)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(CMAKE_VISIBILITY_INLINES_HIDDEN OFF)

if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
    set(CMAKE_BUILD_TYPE Release CACHE STRING "Build type" FORCE)
endif()

set(FASTEL_LLAMA_DIR "${CMAKE_CURRENT_SOURCE_DIR}/third_party/llama.cpp")
if(NOT EXISTS "${FASTEL_LLAMA_DIR}/CMakeLists.txt")
    message(FATAL_ERROR
        "llama.cpp sources not found at ${FASTEL_LLAMA_DIR}.\n"
        "Run: git submodule update --init --recursive   (or see docs/build.md)")
endif()

# ---------------------------------------------------------------------------
# llama.cpp / ggml configuration
#
# We only need the inference library: no tools, no server, no tests, no common.
# Keeping the surface small is what makes the Android and iOS builds tractable.
# ---------------------------------------------------------------------------
set(BUILD_SHARED_LIBS OFF CACHE BOOL "" FORCE)

set(LLAMA_BUILD_COMMON   OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_TESTS    OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_TOOLS    OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_SERVER   OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_APP      OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_MTMD     OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_IS_DEV   OFF CACHE BOOL "" FORCE)
set(LLAMA_OPENSSL        OFF CACHE BOOL "" FORCE)
set(LLAMA_CURL           OFF CACHE BOOL "" FORCE)
set(LLAMA_ALL_WARNINGS   OFF CACHE BOOL "" FORCE)

if(ANDROID)
    # Never assume host CPU features on a cross build; the runtime dispatches
    # on armv8.2-a + dotprod via GGML_CPU_ARM_ARCH instead.
    set(GGML_NATIVE OFF CACHE BOOL "" FORCE)
    if(ANDROID_ABI STREQUAL "arm64-v8a")
        set(GGML_CPU_ARM_ARCH "armv8.2-a+dotprod+fp16" CACHE STRING "" FORCE)
    endif()
    set(GGML_LLAMAFILE OFF CACHE BOOL "" FORCE)
    set(GGML_OPENMP ON CACHE BOOL "" FORCE)
elseif(APPLE)
    set(GGML_NATIVE OFF CACHE BOOL "" FORCE)
    set(GGML_METAL ON CACHE BOOL "" FORCE)
    set(GGML_ACCELERATE ${FASTEL_LLAMA_ACCELERATE} CACHE BOOL "" FORCE)
elseif(MSVC)
    set(GGML_NATIVE ${FASTEL_LLAMA_ACCELERATE} CACHE BOOL "" FORCE)
endif()

if(FASTEL_LLAMA_VULKAN)
    set(GGML_VULKAN ON CACHE BOOL "" FORCE)
endif()

add_subdirectory("${FASTEL_LLAMA_DIR}" "${CMAKE_CURRENT_BINARY_DIR}/llama.cpp" EXCLUDE_FROM_ALL)

# ---------------------------------------------------------------------------
# fastel_core
# ---------------------------------------------------------------------------
set(FASTEL_SOURCES
    src/fastel.cpp
    src/gguf_probe.cpp
    src/edge0_runtime.cpp
)

if(FASTEL_BUILD_SHARED)
    add_library(fastel_core SHARED ${FASTEL_SOURCES})
    target_compile_definitions(fastel_core PRIVATE FASTEL_SHARED_EXPORT)
else()
    add_library(fastel_core STATIC ${FASTEL_SOURCES})
    target_compile_definitions(fastel_core PUBLIC FASTEL_STATIC)
endif()

add_library(fastel::core ALIAS fastel_core)

target_include_directories(fastel_core
    PUBLIC
        "${CMAKE_CURRENT_SOURCE_DIR}/include"
    PRIVATE
        "${CMAKE_CURRENT_SOURCE_DIR}/src"
        "${FASTEL_LLAMA_DIR}/ggml/include"
)

target_link_libraries(fastel_core PRIVATE llama)

if(FASTEL_LLAMA_VULKAN)
    find_package(Vulkan REQUIRED COMPONENTS glslc)
    target_compile_definitions(fastel_core PRIVATE FASTEL_HAVE_VULKAN=1)
    target_include_directories(fastel_core PRIVATE ${Vulkan_INCLUDE_DIRS})
endif()

set_target_properties(fastel_core PROPERTIES
    OUTPUT_NAME "fastel_core"
    RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/bin"
    PUBLIC_HEADER "${CMAKE_CURRENT_SOURCE_DIR}/include/fastel.h"
    CXX_VISIBILITY_PRESET hidden
    VISIBILITY_INLINES_HIDDEN OFF
)

if(ANDROID)
    # Android 15+ devices may use 16 KiB pages; this must be set at link time.
    target_link_options(fastel_core PRIVATE "-Wl,-z,max-page-size=16384")
endif()

if(MSVC)
    target_compile_options(fastel_core PRIVATE /W3 /permissive-)
    # llama/ggml already use the runtime library that matches the Flutter build.
else()
    target_compile_options(fastel_core PRIVATE -Wall -Wextra -Wno-unused-parameter)
endif()

if(FASTEL_BUILD_CLI)
    add_executable(fastel_cli tools/fastel_cli.cpp)
    target_link_libraries(fastel_cli PRIVATE fastel_core)
    set_target_properties(fastel_cli PROPERTIES
        RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/bin")
endif()
