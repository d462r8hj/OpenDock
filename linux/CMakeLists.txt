# OpenDock – Linux-Oberfläche mit Qt 6 und Kirigami (KDE Frameworks 6).
# Läuft unter KDE Plasma, Omarchy/Hyprland, GNOME und anderen Wayland/X11-Desktops.
#
#   cmake -B build -DCMAKE_BUILD_TYPE=Release
#   cmake --build build
#   ./build/opendock-qt          (findet den Kern über OPENDOCK_CORE oder neben sich)
cmake_minimum_required(VERSION 3.21)
project(opendock-qt VERSION 0.2.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.5 REQUIRED COMPONENTS Core Gui Qml Quick QuickControls2 Widgets)
find_package(KF6Kirigami QUIET)
if(NOT KF6Kirigami_FOUND)
    message(WARNING "Kirigami (KF6) nicht gefunden – das Paket wird zur Laufzeit benötigt (Arch: kirigami, Debian/Ubuntu: qml6-module-org-kde-kirigami, Fedora: kf6-kirigami).")
endif()

qt_standard_project_setup(REQUIRES 6.5)

qt_add_executable(opendock-qt src/main.cpp src/core.cpp src/core.h)

qt_add_qml_module(opendock-qt
    URI OpenDock
    VERSION 1.0
    QML_FILES
        qml/Main.qml
        qml/DevicePage.qml
        qml/DataPages.qml
        qml/AutomationPage.qml
        qml/HeadlessPage.qml
        qml/OnboardingPage.qml
        qml/PhoneArt.qml
        qml/Avatar.qml
)

target_link_libraries(opendock-qt PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::Widgets)

include(GNUInstallDirs)
install(TARGETS opendock-qt RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES org.opendock.OpenDock.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
install(FILES org.opendock.OpenDock.metainfo.xml DESTINATION ${CMAKE_INSTALL_DATADIR}/metainfo)
install(FILES org.opendock.OpenDock.png DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/512x512/apps)
