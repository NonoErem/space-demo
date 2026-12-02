cmake_minimum_required(VERSION 3.20)
project(space_game LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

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
