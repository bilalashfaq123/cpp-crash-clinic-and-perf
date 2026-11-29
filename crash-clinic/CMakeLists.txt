cmake_minimum_required(VERSION 3.20)
project(crash_clinic LANGUAGES CXX)

# Two copies of the same small program:
#   before/  the buggy version (six planted bugs)
#   after/   the fixed version
# Both build from this file so every tool sees exactly the same flags.

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

include(cmake/Sanitizers.cmake)

add_subdirectory(before)
add_subdirectory(after)
