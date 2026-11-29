# Compiler warnings and sanitizer switches shared by before/ and after/.
#
#   CLINIC_SANITIZER       "", "address", "undefined", "address,undefined" or "thread"
#   CLINIC_CRT_LEAK_CHECK  MSVC Debug only: print CRT debug-heap leaks at exit

set(CLINIC_SANITIZER "" CACHE STRING
    "Sanitizers to build with: address, undefined, address,undefined, thread (empty = none)")
option(CLINIC_CRT_LEAK_CHECK "MSVC Debug: report heap leaks with the CRT debug heap at exit" OFF)

find_package(Threads REQUIRED)

set(_clinic_is_msvc_cl OFF)
set(_clinic_is_clang_cl OFF)
if(CMAKE_CXX_COMPILER_ID STREQUAL "MSVC")
  set(_clinic_is_msvc_cl ON)
elseif(CMAKE_CXX_COMPILER_ID STREQUAL "Clang" AND CMAKE_CXX_COMPILER_FRONTEND_VARIANT STREQUAL "MSVC")
  set(_clinic_is_clang_cl ON)
endif()

# Locate the sanitizer runtime that has to sit next to the .exe on Windows.
if(CLINIC_SANITIZER AND _clinic_is_msvc_cl)
  get_filename_component(_cl_dir "${CMAKE_CXX_COMPILER}" DIRECTORY)
  set(CLINIC_SANITIZER_RUNTIME_DLL "${_cl_dir}/clang_rt.asan_dynamic-x86_64.dll")
elseif(CLINIC_SANITIZER AND _clinic_is_clang_cl)
  execute_process(COMMAND "${CMAKE_CXX_COMPILER}" /clang:-print-resource-dir
                  OUTPUT_VARIABLE _clang_resource_dir OUTPUT_STRIP_TRAILING_WHITESPACE)
  set(CLINIC_CLANG_RT_DIR "${_clang_resource_dir}/lib/windows")
  if(CLINIC_SANITIZER MATCHES "address")
    set(CLINIC_SANITIZER_RUNTIME_DLL "${CLINIC_CLANG_RT_DIR}/clang_rt.asan_dynamic-x86_64.dll")
  endif()
endif()

function(clinic_configure target variant)
  target_compile_definitions(${target} PRIVATE LEDGER_VARIANT="${variant}")

  if(MSVC)
    target_compile_options(${target} PRIVATE /W4 /permissive- /EHsc /utf-8)
    target_compile_definitions(${target} PRIVATE _CRT_SECURE_NO_WARNINGS NOMINMAX)
  else()
    target_compile_options(${target} PRIVATE -Wall -Wextra -g -fno-omit-frame-pointer)
  endif()
  target_link_libraries(${target} PRIVATE Threads::Threads)

  if(CLINIC_CRT_LEAK_CHECK)
    target_compile_definitions(${target} PRIVATE LEDGER_CRT_LEAK_CHECK=1)
  endif()

  if(NOT CLINIC_SANITIZER)
    return()
  endif()

  if(_clinic_is_msvc_cl)
    if(NOT CLINIC_SANITIZER STREQUAL "address")
      message(FATAL_ERROR "MSVC only supports CLINIC_SANITIZER=address (use clang-cl for undefined)")
    endif()
    target_compile_options(${target} PRIVATE /fsanitize=address /Zi)
    target_link_options(${target} PRIVATE /DEBUG /INCREMENTAL:NO)
  elseif(_clinic_is_clang_cl)
    target_compile_options(${target} PRIVATE -fsanitize=${CLINIC_SANITIZER} /Zi /Oy-)
    target_link_options(${target} PRIVATE /DEBUG /INCREMENTAL:NO "/LIBPATH:${CLINIC_CLANG_RT_DIR}")
    if(CLINIC_SANITIZER MATCHES "address")
      file(GLOB _asan_libs "${CLINIC_CLANG_RT_DIR}/clang_rt.asan_dynamic*-x86_64.lib")
      list(FILTER _asan_libs EXCLUDE REGEX "static_runtime_thunk")
      target_link_libraries(${target} PRIVATE ${_asan_libs})
    endif()
    if(CLINIC_SANITIZER MATCHES "undefined" AND NOT CLINIC_SANITIZER MATCHES "address")
      target_link_libraries(${target} PRIVATE
        "${CLINIC_CLANG_RT_DIR}/clang_rt.ubsan_standalone-x86_64.lib"
        "${CLINIC_CLANG_RT_DIR}/clang_rt.ubsan_standalone_cxx-x86_64.lib")
    endif()
  else()
    # _FORTIFY_SOURCE (on by default in Ubuntu's GCC) wraps memcpy & co. and
    # hides the exact bug type from ASan, so it is switched off here.
    target_compile_options(${target} PRIVATE -fsanitize=${CLINIC_SANITIZER} -U_FORTIFY_SOURCE)
    target_link_options(${target} PRIVATE -fsanitize=${CLINIC_SANITIZER})
  endif()

  # Windows: copy the sanitizer runtime next to the .exe so it runs from any shell.
  if(CLINIC_SANITIZER_RUNTIME_DLL AND EXISTS "${CLINIC_SANITIZER_RUNTIME_DLL}")
    add_custom_command(TARGET ${target} POST_BUILD
      COMMAND ${CMAKE_COMMAND} -E copy_if_different
              "${CLINIC_SANITIZER_RUNTIME_DLL}" "$<TARGET_FILE_DIR:${target}>")
  endif()
endfunction()
