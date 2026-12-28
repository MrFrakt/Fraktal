# Tests of the native bridges and the Windows tray (CHK-03):
#   cmake -S FraktalCore/HMI/native/tests -B build/native-tests
#   cmake --build build/native-tests --config RelWithDebInfo
#   ctest --test-dir build/native-tests -C RelWithDebInfo --output-on-failure
# Our own code builds with warnings as errors and, by default, AddressSanitizer
# (plus UBSan where the compiler has it). No PLC and no TwinCAT are needed.
cmake_minimum_required(VERSION 3.15)
project(fraktal_native_tests LANGUAGES C CXX)
option(FRAKTAL_SANITIZE "Build the tests with sanitizers" ON)
enable_testing()
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

function(fraktal_native_test name)
  target_compile_definitions(${name} PRIVATE _CRT_SECURE_NO_WARNINGS)
  if(MSVC)
    target_compile_options(${name} PRIVATE /EHsc /utf-8 /W3 /WX /wd4244 /wd4267)
    if(FRAKTAL_SANITIZE)
      target_compile_options(${name} PRIVATE /fsanitize=address /Zi)
      target_link_options(${name} PRIVATE /INCREMENTAL:NO)
    endif()
  else()
    target_compile_options(${name} PRIVATE
      $<$<COMPILE_LANGUAGE:CXX>:-Wall -Wextra -Werror -Wno-unused-function>)
    if(FRAKTAL_SANITIZE)
      target_compile_options(${name} PRIVATE
        -fsanitize=address,undefined -fno-sanitize-recover=all -g)
      target_link_options(${name} PRIVATE -fsanitize=address,undefined)
    endif()
  endif()
  add_test(NAME ${name} COMMAND ${name})
endfunction()

add_executable(ads_bridge_test ads_bridge_test.cpp)
target_include_directories(ads_bridge_test PRIVATE ads_stub ../ads)
fraktal_native_test(ads_bridge_test)

add_subdirectory(../opcua opcua)
add_library(open62541_for_tests OBJECT ../opcua/third_party/open62541/open62541.c)
get_target_property(OPCUA_INCLUDES fraktal_opcua INCLUDE_DIRECTORIES)
get_target_property(OPCUA_DEFINITIONS fraktal_opcua COMPILE_DEFINITIONS)
if(NOT OPCUA_DEFINITIONS)
  set(OPCUA_DEFINITIONS "")
endif()
target_include_directories(open62541_for_tests PRIVATE ${OPCUA_INCLUDES})
target_compile_definitions(open62541_for_tests PRIVATE ${OPCUA_DEFINITIONS})
add_executable(opcua_bridge_test opcua_bridge_test.cpp
  $<TARGET_OBJECTS:open62541_for_tests>)
target_include_directories(opcua_bridge_test PRIVATE ../opcua)
target_include_directories(opcua_bridge_test SYSTEM PRIVATE ${OPCUA_INCLUDES})
target_compile_definitions(opcua_bridge_test PRIVATE ${OPCUA_DEFINITIONS})
target_link_libraries(opcua_bridge_test PRIVATE mbedtls mbedx509 mbedcrypto)
if(WIN32)
  target_link_libraries(opcua_bridge_test PRIVATE ws2_32 iphlpapi bcrypt)
endif()
fraktal_native_test(opcua_bridge_test)

if(WIN32)
  add_executable(tray_test tray_test.cpp)
  target_compile_definitions(tray_test PRIVATE UNICODE _UNICODE)
  fraktal_native_test(tray_test)
endif()
