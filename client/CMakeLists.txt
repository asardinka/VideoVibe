cmake_minimum_required(VERSION 3.24)
project(VideoVibeComponents VERSION 1.0.0 LANGUAGES CXX)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui)
add_library(videovibe_components STATIC
    ui/client/board_document.cpp
    ui/client/board_document.h)
target_compile_features(videovibe_components PUBLIC cxx_std_20)
target_include_directories(videovibe_components PUBLIC ui/client)
target_link_libraries(videovibe_components PUBLIC Qt6::Core Qt6::Gui)
if(WIN32)
    target_sources(videovibe_components PRIVATE ui/client/windows_frame.cpp ui/client/windows_frame.h)
    target_link_libraries(videovibe_components PRIVATE user32)
endif()

include(CTest)
option(VIDEOVIBE_TEST_QML "Run the local Qt Quick examples and interaction tests" OFF)
option(VIDEOVIBE_TEST_JAVA "Test Android notification state using a desktop JDK" OFF)

if(BUILD_TESTING AND NOT CMAKE_CROSSCOMPILING)
    add_executable(document_test tests/document_test.cpp)
    target_link_libraries(document_test PRIVATE videovibe_components)
    add_test(NAME checkpoint_restore COMMAND document_test)

    if(VIDEOVIBE_TEST_QML)
        find_package(Qt6 6.8 REQUIRED COMPONENTS QuickControls2 QuickTest)
        get_target_property(qmake_path Qt6::qmake IMPORTED_LOCATION)
        get_filename_component(qt_bin "${qmake_path}" DIRECTORY)
        find_program(QML_TEST_RUNNER qmltestrunner HINTS "${qt_bin}" NO_DEFAULT_PATH REQUIRED)
        foreach(suite IN ITEMS access boardfloat chat)
            add_test(NAME qml_${suite}
                COMMAND "${QML_TEST_RUNNER}" -platform offscreen
                    -input "${CMAKE_CURRENT_SOURCE_DIR}/tests/${suite}")
            set_tests_properties(qml_${suite} PROPERTIES TIMEOUT 90 ENVIRONMENT
                "QT_QUICK_BACKEND=software;QT_QUICK_CONTROLS_STYLE=Fusion;QML_DISABLE_DISK_CACHE=1")
        endforeach()
    endif()

    if(VIDEOVIBE_TEST_JAVA)
        find_package(Java 17 REQUIRED COMPONENTS Development)
        set(package ru/asard/videovibe)
        set(classes "${CMAKE_CURRENT_BINARY_DIR}/java")
        set(inputs
            "${CMAKE_CURRENT_SOURCE_DIR}/platform/android-client/src/${package}/CallNotificationState.java"
            "${CMAKE_CURRENT_SOURCE_DIR}/tests/CallNotificationStateTest.java")
        set(test_class "${classes}/${package}/CallNotificationStateTest.class")
        add_custom_command(OUTPUT "${test_class}"
            COMMAND "${CMAKE_COMMAND}" -E make_directory "${classes}"
            COMMAND "${Java_JAVAC_EXECUTABLE}" -encoding UTF-8 --release 11 -d "${classes}" ${inputs}
            DEPENDS ${inputs} VERBATIM)
        add_custom_target(notification_test ALL DEPENDS "${test_class}")
        add_test(NAME notification_state COMMAND "${Java_JAVA_EXECUTABLE}" -cp "${classes}"
            ru.asard.videovibe.CallNotificationStateTest)
    endif()
endif()
