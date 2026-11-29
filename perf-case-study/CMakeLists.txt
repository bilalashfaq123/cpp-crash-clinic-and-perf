cmake_minimum_required(VERSION 3.20)
project(logstat_perf LANGUAGES CXX)

# logstat: per-route latency report for a web access log, in four versions
# (v0 baseline -> v3 parallel). gen_logs writes a deterministic test log.

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)
if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
  set(CMAKE_BUILD_TYPE Release CACHE STRING "Build type" FORCE)
endif()

find_package(Threads REQUIRED)

function(logstat_flags target)
  if(MSVC)
    # Release keeps full optimisation (/O2 /Ob2) and adds a PDB so the
    # profiler and debuggers can name functions. /OPT:ICF is left off: it
    # merges identical functions, and profiles then show the wrong names.
    target_compile_options(${target} PRIVATE /W4 /permissive- /EHsc /utf-8 $<$<CONFIG:Release>:/Zi>)
    target_compile_definitions(${target} PRIVATE _CRT_SECURE_NO_WARNINGS NOMINMAX)
    target_link_options(${target} PRIVATE $<$<CONFIG:Release>:/DEBUG /OPT:REF>)
  else()
    target_compile_options(${target} PRIVATE -Wall -Wextra -g -fno-omit-frame-pointer)
  endif()
endfunction()

add_executable(gen_logs src/gen_logs.cpp)
logstat_flags(gen_logs)

add_executable(logstat
  src/main.cpp
  src/report.cpp
  src/v0_baseline.cpp
  src/v1_manual_parse.cpp
  src/v2_bulk_read_hash.cpp
  src/v3_parallel.cpp
)
if(WIN32)
  target_sources(logstat PRIVATE src/sampling_profiler_win.cpp)
  target_link_libraries(logstat PRIVATE dbghelp winmm)
else()
  target_sources(logstat PRIVATE src/sampling_profiler_stub.cpp)
endif()
target_link_libraries(logstat PRIVATE Threads::Threads)
logstat_flags(logstat)
