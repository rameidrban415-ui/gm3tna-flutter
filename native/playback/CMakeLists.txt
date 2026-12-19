cmake_minimum_required(VERSION 3.18)
project(rooh_playback LANGUAGES C CXX)
# «error C1090: PDB API call failed, error code '5' … opus.pdb»: ملفات opus
# تنبني سوية وكلها تكتب بنفس ملف opus.pdb، وأحياناً (أو برنامج الحماية)
# الملف ينقفل فالبناء يفشل. معلومات التصحيح تنحط داخل كل ملف (/Z7) بدل ملف
# PDB مشترك، و/FS يخلي الكتابة بالدور إذا بقى PDB.
if(MSVC)
  foreach(flag_var CMAKE_C_FLAGS_DEBUG CMAKE_C_FLAGS_RELWITHDEBINFO
                   CMAKE_CXX_FLAGS_DEBUG CMAKE_CXX_FLAGS_RELWITHDEBINFO)
    string(REPLACE "/Zi" "/Z7" ${flag_var} "${${flag_var}}")
    string(REPLACE "/ZI" "/Z7" ${flag_var} "${${flag_var}}")
  endforeach()
  set(CMAKE_MSVC_DEBUG_INFORMATION_FORMAT "$<$<CONFIG:Debug,RelWithDebInfo>:Embedded>")
  add_compile_options(/FS)
endif()
# Flutter uses a generator expression for the Windows runner install directory.
# Opus configures its package metadata before that expression can be evaluated.
if(WIN32 AND NOT IS_ABSOLUTE "${CMAKE_INSTALL_PREFIX}")
  set(CMAKE_INSTALL_PREFIX "${CMAKE_CURRENT_BINARY_DIR}/opus-install")
endif()
if(POLICY CMP0135)
  cmake_policy(SET CMP0135 NEW)
endif()
include(FetchContent)
FetchContent_Declare(opus
  URL https://downloads.xiph.org/releases/opus/opus-1.5.2.tar.gz
  URL_HASH SHA256=65c1d2f78b9f2fb20082c38cbe47c951ad5839345876e46941612ee87f9a7ce1)
set(OPUS_BUILD_SHARED_LIBRARY OFF)
set(OPUS_BUILD_PROGRAMS OFF)
set(OPUS_BUILD_TESTING OFF)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
FetchContent_MakeAvailable(opus)
add_library(rooh_playback STATIC playback.cpp)
target_include_directories(rooh_playback PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}")
target_link_libraries(rooh_playback PRIVATE opus)
