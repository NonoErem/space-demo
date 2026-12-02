cmake_minimum_required(VERSION 3.20)
project(space_game LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

option(BUILD_GODOT_BRIDGE "Build the Godot extension (needs the godot-cpp submodule)" OFF)
if(BUILD_GODOT_BRIDGE)
    # Added before our targets: godot-cpp picks the MSVC runtime library, and
    # core must be compiled with the same one.
    set(GODOTCPP_API_VERSION "4.6" CACHE STRING "Godot version to target")
    # Keeps warnings from godot-cpp headers out of our build output.
    set(GODOTCPP_SYSTEM_HEADERS ON CACHE BOOL "Treat godot-cpp headers as system headers")
    add_subdirectory(bridge/godot-cpp EXCLUDE_FROM_ALL)
endif()

add_library(core STATIC core/src/ship.cpp)
target_include_directories(core PUBLIC core/include)
if(MSVC)
    target_compile_options(core PRIVATE /W4)
else()
    target_compile_options(core PRIVATE -Wall -Wextra -Wpedantic)
endif()

enable_testing()
add_executable(ship_test tests/ship_test.cpp)
target_link_libraries(ship_test PRIVATE core)
add_test(NAME ship_test COMMAND ship_test)

if(BUILD_GODOT_BRIDGE)
    add_library(space_bridge SHARED
        bridge/src/register_types.cpp
        bridge/src/ship_node.cpp)
    target_link_libraries(space_bridge PRIVATE core godot::cpp)
    if(MSVC)
        target_compile_options(space_bridge PRIVATE /W4)
    else()
        target_compile_options(space_bridge PRIVATE -Wall -Wextra)
    endif()
    # Same file name and folder for every configuration, so that
    # godot/space_bridge.gdextension always finds it.
    set_target_properties(space_bridge PROPERTIES
        PREFIX ""
        RUNTIME_OUTPUT_DIRECTORY "$<1:${CMAKE_SOURCE_DIR}/godot/bin>"
        LIBRARY_OUTPUT_DIRECTORY "$<1:${CMAKE_SOURCE_DIR}/godot/bin>")
endif()
