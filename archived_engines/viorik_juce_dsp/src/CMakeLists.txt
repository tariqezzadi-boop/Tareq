cmake_minimum_required(VERSION 3.22.1)
project(viorik_juce_dsp VERSION 1.0.0 LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

option(VIORIK_FETCH_JUCE "Fetch official JUCE 8.0.17-security SDK during build" ON)

add_library(viorik_juce_dsp SHARED
    viorik_juce_engine.cpp
)

set_target_properties(viorik_juce_dsp PROPERTIES
    PUBLIC_HEADER viorik_juce_engine.hpp
    CXX_VISIBILITY_PRESET default
    VISIBILITY_INLINES_HIDDEN OFF
)

if(VIORIK_FETCH_JUCE)
    include(FetchContent)
    set(JUCE_MODULES_ONLY ON CACHE BOOL "" FORCE)
    set(JUCE_BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
    set(JUCE_BUILD_EXTRAS OFF CACHE BOOL "" FORCE)

    if(CMAKE_VERSION VERSION_GREATER_EQUAL "3.24")
        FetchContent_Declare(
            juce
            URL https://github.com/juce-framework/JUCE/archive/refs/tags/8.0.17-security.tar.gz
            DOWNLOAD_EXTRACT_TIMESTAMP TRUE
        )
    else()
        FetchContent_Declare(
            juce
            URL https://github.com/juce-framework/JUCE/archive/refs/tags/8.0.17-security.tar.gz
        )
    endif()
    FetchContent_MakeAvailable(juce)

    target_compile_definitions(viorik_juce_dsp PRIVATE
        JUCE_GLOBAL_MODULE_SETTINGS_INCLUDED=1
        JUCE_CORE_INCLUDE_JNI_HELPERS=1
        JUCE_STANDALONE_APPLICATION=0
        JUCE_WEB_BROWSER=0
        JUCE_USE_CURL=0
        JUCE_USE_MP3AUDIOFORMAT=1
        JUCE_USE_FLAC=1
        JUCE_USE_OGGVORBIS=1
        JUCE_USE_ANDROID_OBOE=1
        JUCE_USE_ANDROID_OBOE_STABILIZED_CALLBACK=0
        JUCE_DSP_ENABLE_SNAP_TO_ZERO=1
        JUCE_DISPLAY_SPLASH_SCREEN=0
        JUCE_REPORT_APP_USAGE=0
    )

    target_link_libraries(viorik_juce_dsp PRIVATE
        juce::juce_dsp
        juce::juce_audio_devices
        juce::juce_audio_formats
        juce::juce_audio_basics
        juce::juce_events
        juce::juce_core
    )
endif()

if(ANDROID)
    # Required for Android 15+ 16KB page-size Google Play compatibility
    target_link_options(viorik_juce_dsp PRIVATE "-Wl,-z,max-page-size=16384")
    target_link_libraries(viorik_juce_dsp PRIVATE android log OpenSLES)
endif()
