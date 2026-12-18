cmake_minimum_required(VERSION 3.19)

if(NOT DEFINED VERSION)
    execute_process(COMMAND git describe --tags --abbrev=0
        WORKING_DIRECTORY "${CMAKE_SOURCE_DIR}"
        OUTPUT_VARIABLE VERSION
        OUTPUT_STRIP_TRAILING_WHITESPACE
    )

    if("${VERSION}" STREQUAL "")
        message(FATAL_ERROR "VERSION is not set and failed to get from git")
    endif()
endif()

if(NOT DEFINED GIT_REVISION)
    execute_process(COMMAND git rev-parse HEAD
        WORKING_DIRECTORY "${CMAKE_SOURCE_DIR}"
        OUTPUT_VARIABLE GIT_REVISION
        OUTPUT_STRIP_TRAILING_WHITESPACE
    )

    if("${GIT_REVISION}" STREQUAL "")
        message(FATAL_ERROR "GIT_REVISION is not set and failed to get from git")
    endif()
endif()

string(REGEX REPLACE "^v" "" VERSION "${VERSION}")

project(caelestia-shell VERSION ${VERSION} LANGUAGES CXX)

include(GNUInstallDirs)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/lib")

set(DISTRIBUTOR "Unset" CACHE STRING "Distributor")
set(ENABLE_MODULES "extras;plugin;shell" CACHE STRING "Modules to build/install")
set(INSTALL_LIBDIR "${CMAKE_INSTALL_LIBDIR}/caelestia" CACHE STRING "Library install dir")
set(INSTALL_QMLDIR "${CMAKE_INSTALL_LIBDIR}/qt6/qml" CACHE STRING "QML install dir")
set(INSTALL_QSCONFDIR "${CMAKE_INSTALL_SYSCONFDIR}/xdg/quickshell/caelestia" CACHE STRING "Quickshell config install dir")

add_compile_definitions(
    QT_NO_CAST_FROM_ASCII
    QT_NO_CAST_TO_ASCII
    QT_NO_CAST_FROM_BYTEARRAY
)

add_compile_options(
    -Wall -Wextra -Wpedantic -Wshadow -Wconversion
    -Wold-style-cast -Wnull-dereference -Wdouble-promotion
    -Wformat=2 -Wfloat-equal -Woverloaded-virtual
    -Wsign-conversion -Wredundant-decls -Wswitch
    -Wunreachable-code
)

if(CMAKE_CXX_COMPILER_ID MATCHES "Clang")
    add_compile_options(-Wunused-lambda-capture -Wno-nonportable-include-path)
endif()

if("extras" IN_LIST ENABLE_MODULES)
    add_subdirectory(extras)
endif()

if("plugin" IN_LIST ENABLE_MODULES)
    add_subdirectory(plugin)
endif()

if("shell" IN_LIST ENABLE_MODULES)
    foreach(dir assets components daemons modules services utils)
        # *.in are configure_file templates (assets/greeter/caend-greeter.in), installed elsewhere
        install(DIRECTORY ${dir} DESTINATION "${INSTALL_QSCONFDIR}" PATTERN "*.in" EXCLUDE)
    endforeach()

    install(PROGRAMS assets/wrap_term_launch.sh DESTINATION "${INSTALL_QSCONFDIR}/assets")
    # Walker spotlight theme, config and setup.sh (run from the install dir; README: Walker spotlight)
    install(DIRECTORY walker DESTINATION "${INSTALL_QSCONFDIR}" USE_SOURCE_PERMISSIONS)
    # sudo's password dialog: the SUDO_ASKPASS helper, and the sudo that the session puts first on PATH (docs/sudo.md)
    install(PROGRAMS assets/caend-askpass DESTINATION "${CMAKE_INSTALL_BINDIR}")
    # sudo caend-face install: Howdy for polkit and sudo, scanning only on an empty password
    install(PROGRAMS assets/caend-face DESTINATION "${CMAKE_INSTALL_BINDIR}")
    # sudo caend-keyring seal/install: a face login unlocks the GNOME keyring from a TPM-sealed password
    install(PROGRAMS assets/caend-keyring DESTINATION "${CMAKE_INSTALL_BINDIR}")
    # rbw's pinentry: the sealed master password, released by pkexec after a face/password check (README: rbw)
    install(PROGRAMS assets/caend-rbw DESTINATION "${CMAKE_INSTALL_BINDIR}")
    set(CAEND_RBW "${CMAKE_INSTALL_FULL_BINDIR}/caend-rbw")
    configure_file(assets/polkit/org.caend.rbw.policy.in "${CMAKE_BINARY_DIR}/org.caend.rbw.policy" @ONLY)
    install(FILES "${CMAKE_BINARY_DIR}/org.caend.rbw.policy" DESTINATION "${CMAKE_INSTALL_DATADIR}/polkit-1/actions")
    # Next to the helper (bin/../share/caend/bin), where hypr/hyprland/env.lua finds it from the helper's path
    install(PROGRAMS assets/bin/sudo DESTINATION "${CMAKE_INSTALL_DATADIR}/caend/bin")
    # hidraw access for the mouse battery in the bar's battery popout
    install(FILES assets/udev/70-caend-hid-battery.rules DESTINATION "lib/udev/rules.d")
    # udev only applies new rules to nodes that appear later: re-trigger hidraw so an already-plugged dongle works.
    # Skipped for staged (DESTDIR) package builds, failures ignored (no udev, not root).
    install(CODE [[
        find_program(UDEVADM udevadm)
        if(UDEVADM AND "$ENV{DESTDIR}" STREQUAL "")
            execute_process(COMMAND "${UDEVADM}" control --reload-rules RESULT_VARIABLE _r)
            execute_process(COMMAND "${UDEVADM}" trigger --subsystem-match=hidraw RESULT_VARIABLE _r)
        endif()
    ]])

    file(READ shell.qml SHELL_QML)
    string(REPLACE "settings.watchFiles: true" "settings.watchFiles: false" SHELL_QML "${SHELL_QML}")
    file(WRITE "${CMAKE_BINARY_DIR}/qml/shell.qml" "${SHELL_QML}")
    install(FILES "${CMAKE_BINARY_DIR}/qml/shell.qml" DESTINATION "${INSTALL_QSCONFDIR}")

    install(FILES LICENSE DESTINATION "${INSTALL_QSCONFDIR}")

    # Login screen (docs/greeter.md): greetd runs caend-greeter, which runs greeter.qml in a bare compositor
    install(FILES greeter.qml DESTINATION "${INSTALL_QSCONFDIR}")
    install(FILES assets/greeter/hyprland.lua assets/greeter/niri.kdl DESTINATION "${CMAKE_INSTALL_DATADIR}/caend/greeter")
    get_filename_component(GREETER_QSCONF "${INSTALL_QSCONFDIR}" ABSOLUTE BASE_DIR "${CMAKE_INSTALL_PREFIX}")
    set(GREETER_DATA "${CMAKE_INSTALL_FULL_DATADIR}/caend/greeter")
    configure_file(assets/greeter/caend-greeter.in "${CMAKE_BINARY_DIR}/caend-greeter" @ONLY)
    install(PROGRAMS "${CMAKE_BINARY_DIR}/caend-greeter" DESTINATION "${CMAKE_INSTALL_BINDIR}")
endif()
