cmake_minimum_required(VERSION 3.12)
# Set before project(), or the driver is built for this Mac only: one architecture and its own macOS version.
set(CMAKE_OSX_ARCHITECTURES "arm64;x86_64" CACHE STRING "")
set(CMAKE_OSX_DEPLOYMENT_TARGET "14.0" CACHE STRING "")
project(SideMic CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(CODESIGN_ID "-" CACHE STRING "Signing identity, ad hoc by default")
set(DRIVER_UID "A4AE1D23-0BB2-475D-B6E2-DEB904635F98")
set(DRIVER_ENTRYPOINT "SideMicEntryPoint")
# The name people see in microphone lists. The bundle filename and device UID do not follow it.
set(SIDEMIC_DEVICE_NAME "SideMic" CACHE STRING "Device name shown to users")

include(ExternalProject)
ExternalProject_Add(libASPL
  GIT_REPOSITORY https://github.com/gavv/libASPL.git
  GIT_TAG 633e0f70203edd87d320fc5a3cae901e1363aac5
  INSTALL_DIR ${CMAKE_CURRENT_BINARY_DIR}/libASPL
  UPDATE_DISCONNECTED YES
  LIST_SEPARATOR |
  CMAKE_ARGS -DCMAKE_INSTALL_PREFIX=<INSTALL_DIR> -DCMAKE_BUILD_TYPE=Release -Wno-dev
    -DCMAKE_OSX_ARCHITECTURES=arm64|x86_64 -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0
)

add_library(SideMic MODULE Driver.cpp)
add_dependencies(SideMic libASPL)
target_compile_definitions(SideMic PRIVATE SIDEMIC_DEVICE_NAME="${SIDEMIC_DEVICE_NAME}")
target_include_directories(SideMic SYSTEM PRIVATE ${CMAKE_CURRENT_BINARY_DIR}/libASPL/include)
target_link_libraries(SideMic PRIVATE
  ${CMAKE_CURRENT_BINARY_DIR}/libASPL/lib/libASPL.a "-framework CoreFoundation")
set_target_properties(SideMic PROPERTIES
  PREFIX "" SUFFIX "" BUNDLE true BUNDLE_EXTENSION driver
  MACOSX_BUNDLE_INFO_PLIST ${CMAKE_CURRENT_SOURCE_DIR}/Info.plist.in
  MACOSX_BUNDLE_BUNDLE_NAME "${SIDEMIC_DEVICE_NAME}"
  MACOSX_BUNDLE_GUI_IDENTIFIER com.joshuabascos.sidemic.driver
  MACOSX_BUNDLE_SHORT_VERSION_STRING 1.0.0
  MACOSX_BUNDLE_COPYRIGHT "Copyright 2026 Joshua Bascos")
# The libASPL licence, and those of the Apple code inside it, ship in the bundle. Signing comes after, so that they are sealed too.
set(ASPL_SOURCE ${CMAKE_CURRENT_BINARY_DIR}/libASPL-prefix/src/libASPL)
set(DRIVER_RESOURCES ${CMAKE_CURRENT_BINARY_DIR}/SideMic.driver/Contents/Resources)
add_custom_command(TARGET SideMic POST_BUILD VERBATIM
  COMMAND ${CMAKE_COMMAND} -E copy ${ASPL_SOURCE}/LICENSE ${DRIVER_RESOURCES}/libASPL-LICENSE.txt
  COMMAND ${CMAKE_COMMAND} -E copy ${ASPL_SOURCE}/LICENSE.apple2012 ${DRIVER_RESOURCES}/libASPL-LICENSE.apple2012.txt
  COMMAND ${CMAKE_COMMAND} -E copy ${ASPL_SOURCE}/LICENSE.apple2020 ${DRIVER_RESOURCES}/libASPL-LICENSE.apple2020.txt
  COMMAND codesign --force --options runtime -s "${CODESIGN_ID}" "${CMAKE_CURRENT_BINARY_DIR}/SideMic.driver")

enable_testing()
add_executable(DriverTest Tests/DriverTest.cpp)
add_dependencies(DriverTest SideMic)
target_compile_options(DriverTest PRIVATE -Wall -Wextra)
target_compile_definitions(DriverTest PRIVATE SIDEMIC_DEVICE_NAME="${SIDEMIC_DEVICE_NAME}")
target_link_libraries(DriverTest PRIVATE "-framework CoreFoundation")
add_test(NAME DriverTest COMMAND DriverTest ${CMAKE_CURRENT_BINARY_DIR}/SideMic.driver)
