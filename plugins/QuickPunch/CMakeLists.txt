cmake_minimum_required(VERSION 3.16)
project(reaper_quickpunch LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

set(REAPER_SDK_DIR "${CMAKE_SOURCE_DIR}/sdk" CACHE PATH "Path to REAPER SDK")
set(WDL_DIR "${CMAKE_SOURCE_DIR}/WDL/WDL" CACHE PATH "Path to WDL/WDL")

if(APPLE)
  set(CMAKE_OSX_ARCHITECTURES "arm64;x86_64")
  add_library(reaper_quickpunch SHARED
    src/main.cpp
    "${WDL_DIR}/swell/swell-modstub.mm"
  )
  target_compile_definitions(reaper_quickpunch PRIVATE SWELL_PROVIDED_BY_APP)
  target_link_libraries(reaper_quickpunch PRIVATE "-framework Cocoa")
  set_target_properties(reaper_quickpunch PROPERTIES PREFIX "")
elseif(WIN32)
  add_library(reaper_quickpunch SHARED
    src/main.cpp
  )
  if(MINGW)
    # Install as a single DLL without MinGW runtime dependencies.
    target_link_options(reaper_quickpunch PRIVATE -static)
  endif()
  set_target_properties(reaper_quickpunch PROPERTIES
    PREFIX ""
    OUTPUT_NAME "reaper_quickpunch-x64"
  )
elseif(UNIX)
  add_library(reaper_quickpunch SHARED
    src/main.cpp
    "${WDL_DIR}/swell/swell-modstub-generic.cpp"
  )
  target_compile_definitions(reaper_quickpunch PRIVATE SWELL_PROVIDED_BY_APP)
  target_link_libraries(reaper_quickpunch PRIVATE dl)
  set_target_properties(reaper_quickpunch PROPERTIES
    PREFIX ""
    OUTPUT_NAME "reaper_quickpunch-x86_64"
  )
endif()

target_include_directories(reaper_quickpunch PRIVATE
  "${REAPER_SDK_DIR}"
  "${WDL_DIR}"
)
