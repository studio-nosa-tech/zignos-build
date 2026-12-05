cmake_minimum_required(VERSION 3.21)
project(zignos-installer-gui LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.5 REQUIRED COMPONENTS Core Gui Qml Quick QuickControls2)

qt_standard_project_setup()

qt_add_executable(zignos-installer-gui
    main.cpp
    backend.cpp
    backend.h
)

target_link_libraries(zignos-installer-gui PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Qml
    Qt6::Quick
    Qt6::QuickControls2
)

file(GLOB_RECURSE QML_FILES CONFIGURE_DEPENDS
    "${CMAKE_CURRENT_SOURCE_DIR}/qml/*.qml"
    "${CMAKE_CURRENT_SOURCE_DIR}/qml/*.js"
)

qt_add_resources(zignos-installer-gui "appresources"
    PREFIX "/"
    BASE "${CMAKE_CURRENT_SOURCE_DIR}"
    FILES
        ${QML_FILES}
        assets/logo.png
        assets/planet.jpg
        fonts/Michroma-Regular.ttf
        i18n/en.json
)

install(TARGETS zignos-installer-gui RUNTIME DESTINATION bin)
