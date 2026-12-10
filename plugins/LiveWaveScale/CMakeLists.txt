cmake_minimum_required(VERSION 3.16)
project(reaper_livewavescale LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

set(REAPER_SDK_DIR "${CMAKE_SOURCE_DIR}/../QuickPunch/sdk" CACHE PATH "Path to REAPER SDK")
set(WDL_DIR "${CMAKE_SOURCE_DIR}/../QuickPunch/WDL/WDL" CACHE PATH "Path to WDL/WDL")

if(APPLE)
  set(CMAKE_OSX_ARCHITECTURES "arm64;x86_64")
  add_library(reaper_livewavescale SHARED
    src/main.cpp
    src/wave_overlay_mac.mm
    "${WDL_DIR}/swell/swell-modstub.mm"
  )
  target_compile_definitions(reaper_livewavescale PRIVATE SWELL_PROVIDED_BY_APP)
  target_link_libraries(reaper_livewavescale PRIVATE "-framework Cocoa")
  set_target_properties(reaper_livewavescale PROPERTIES PREFIX "")
elseif(WIN32)
  add_library(reaper_livewavescale SHARED
    src/main.cpp
    src/wave_overlay_win.cpp
  )
  target_link_libraries(reaper_livewavescale PRIVATE user32 gdi32 gdiplus)
  if(MINGW)
    # The plugin is installed as a single DLL; do not require MinGW runtime DLLs.
    target_link_options(reaper_livewavescale PRIVATE -static)
  endif()
  set_target_properties(reaper_livewavescale PROPERTIES
    PREFIX ""
    OUTPUT_NAME "reaper_livewavescale-x64"
  )
elseif(UNIX)
  add_library(reaper_livewavescale SHARED
    src/main.cpp
    "${WDL_DIR}/swell/swell-modstub-generic.cpp"
  )
  target_compile_definitions(reaper_livewavescale PRIVATE SWELL_PROVIDED_BY_APP)
  target_link_libraries(reaper_livewavescale PRIVATE dl)
  set_target_properties(reaper_livewavescale PROPERTIES
    PREFIX ""
    OUTPUT_NAME "reaper_livewavescale-x86_64"
  )
endif()

target_include_directories(reaper_livewavescale PRIVATE
  "${REAPER_SDK_DIR}"
  "${WDL_DIR}"
)
