# The C++ GDExtension (bridge/): only what GDScript was measured too slow for.
# Build commands are in CLAUDE.md; the library goes to godot/bin/.
cmake_minimum_required(VERSION 3.20)
project(space_game LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

set(GODOTCPP_API_VERSION "4.6" CACHE STRING "Godot version to target")
# Keeps warnings from godot-cpp headers out of our build output.
set(GODOTCPP_SYSTEM_HEADERS ON CACHE BOOL "Treat godot-cpp headers as system headers")
add_subdirectory(bridge/godot-cpp EXCLUDE_FROM_ALL)

add_library(space_bridge SHARED
    bridge/src/register_types.cpp
    bridge/src/height_field.cpp)
target_link_libraries(space_bridge PRIVATE godot::cpp)
if(MSVC)
    # /fp:precise: no fused multiply-adds, so that sums stay the same as
    # GDScript's, bit for bit.
    target_compile_options(space_bridge PRIVATE /W4 /fp:precise)
else()
    target_compile_options(space_bridge PRIVATE -Wall -Wextra -ffp-contract=off)
endif()
# Same file name and folder for every configuration, so that
# godot/space_bridge.gdextension always finds it.
set_target_properties(space_bridge PROPERTIES
    PREFIX ""
    OUTPUT_NAME "space_bridge"
    RUNTIME_OUTPUT_DIRECTORY "$<1:${CMAKE_SOURCE_DIR}/godot/bin>"
    LIBRARY_OUTPUT_DIRECTORY "$<1:${CMAKE_SOURCE_DIR}/godot/bin>")
