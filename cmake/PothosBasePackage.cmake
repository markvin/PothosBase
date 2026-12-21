########################################################################
# Packages of the aggregate build (included by CMakeLists.txt after the
# repositories are added).
#
# POTHOS_BASE_PACKAGE selects the CPack configuration:
#   ""       no packages (default)
#   "single" one Debian package pothos-base with all repositories of this
#            build: run `cpack` (or the target `package`) in the build dir
#   "split"  one Debian package for each repository (pothos-core,
#            pothos-blocks, ...), each with the version of its
#            Changelog.txt: run the target pothos_base_packages (`cpack`
#            alone gives only pothos-core)
# The split packages come from the install scripts of the build dir of
# each repository (CPACK_INSTALL_CMAKE_PROJECTS): the repositories need
# no install components. A toolkit package depends on pothos-core. It also
# depends on the toolkits that it needs at run time
# (pothos_base_package_depends); all have the versions of this build. It
# recommends the toolkits that its self-tests use
# (pothos_base_package_recommends). dpkg-shlibdeps gives the dependencies
# on the system libraries.
#
# POTHOS_BASE_INSTALL_FREEDESKTOP installs the menu launcher, the MIME
# type and the icons of PothosFlow into share/applications, share/mime and
# share/icons (the packages of a distribution; dpkg and pacman update the
# caches with their triggers and hooks). With split packages, the package
# of flow holds these files.
#
# POTHOS_BASE_PACKAGE_PRIVATE_LIBDIRS (POTHOS_BASE_PACKAGE=single): dirs
# under the install prefix with private shared libraries (for example a
# Qwt for Qt 6 that the distribution does not have). Their libraries go
# into the package at the same path; the binaries find them with their
# RPATH. The split packages hold no private libraries: their libraries
# must come from the packages of the distribution.
#
# Each package has the file share/doc/<package>/copyright with the license
# of Pothos. The DEB generator of CPack does not make it: the rules are in
# the install script of PothosBase, and a split package takes its component
# from there (pothos_base_package_copyright), as for the desktop files.
########################################################################

set(POTHOS_BASE_PACKAGE "" CACHE STRING "Debian packages with CPack: empty (none), single or split")
set_property(CACHE POTHOS_BASE_PACKAGE PROPERTY STRINGS "" single split)
option(POTHOS_BASE_INSTALL_FREEDESKTOP "Install the menu launcher, MIME type and icons of PothosFlow into share/" OFF)
set(POTHOS_BASE_PACKAGE_PRIVATE_LIBDIRS "" CACHE STRING
    "Dirs under the install prefix whose shared libraries go into the package (list; POTHOS_BASE_PACKAGE=single)")
set(POTHOS_BASE_PACKAGE_RELEASE "1" CACHE STRING "The Debian revision of the packages")

if (NOT POTHOS_BASE_PACKAGE STREQUAL "" AND NOT POTHOS_BASE_PACKAGE STREQUAL "single"
    AND NOT POTHOS_BASE_PACKAGE STREQUAL "split")
    message(FATAL_ERROR "PothosBase: POTHOS_BASE_PACKAGE=${POTHOS_BASE_PACKAGE}: use single, split or empty")
endif ()
if (POTHOS_BASE_PACKAGE STREQUAL "split" AND POTHOS_BASE_PACKAGE_PRIVATE_LIBDIRS)
    message(FATAL_ERROR "PothosBase: POTHOS_BASE_PACKAGE_PRIVATE_LIBDIRS is only for POTHOS_BASE_PACKAGE=single: "
        "the package of one repository cannot hold a private library. "
        "The split packages get their libraries from the packages of the distribution.")
endif ()

#pothos_base_changelog_version(<var> <dir>): the version of the first
#"Release X.Y.Z (" line of <dir>/Changelog.txt
function(pothos_base_changelog_version var dir)
    file(READ "${dir}/Changelog.txt" text)
    string(REGEX MATCH "Release ([0-9]+\\.[0-9]+\\.[0-9]+) \\(" match "${text}")
    if (NOT match)
        message(FATAL_ERROR "PothosBase: no release version in ${dir}/Changelog.txt")
    endif ()
    set(${var} "${CMAKE_MATCH_1}" PARENT_SCOPE)
endfunction()

#pothos_base_package_copyright(<package> <component>): the file
#share/doc/<package>/copyright with the license of Pothos
function(pothos_base_package_copyright package component)
    install(FILES "${PROJECT_SOURCE_DIR}/LICENSE_1_0.txt"
        DESTINATION "${CMAKE_INSTALL_DATAROOTDIR}/doc/${package}"
        RENAME copyright COMPONENT "${component}")
endfunction()

########################################################################
# The desktop integration of PothosFlow (freedesktop.org): the component
# pothos_freedesktop. Its rules are in the install script of PothosBase,
# thus the package of flow takes this component from there.
# GNUInstallDirs gives the data dir in this scope: the repositories
# include the module, the top level of PothosBase does not (CMake 4.1 and
# later: the cache has no value for the dirs that depend on another dir).
########################################################################
set(pothos_base_freedesktop OFF)
if (POTHOS_BASE_INSTALL_FREEDESKTOP AND POTHOS_BASE_WITH_FLOW AND UNIX AND NOT APPLE)
    include(GNUInstallDirs)
    set(pothos_base_freedesktop ON)
    set(desktop_dir "${pothos_base_flow_dir}/Desktop")
    install(FILES "${desktop_dir}/pothos-flow.desktop"
        DESTINATION ${CMAKE_INSTALL_DATADIR}/applications COMPONENT pothos_freedesktop)
    install(FILES "${desktop_dir}/pothos-flow.xml"
        DESTINATION ${CMAKE_INSTALL_DATADIR}/mime/packages COMPONENT pothos_freedesktop)
    foreach(size 16 22 32 48 64 128)
        set(icon_dir ${CMAKE_INSTALL_DATADIR}/icons/hicolor/${size}x${size})
        install(FILES "${desktop_dir}/pothos-flow-${size}.png" DESTINATION "${icon_dir}/apps"
            RENAME pothos-flow.png COMPONENT pothos_freedesktop)
        install(FILES "${desktop_dir}/pothos-flow-${size}.png" DESTINATION "${icon_dir}/mimetypes"
            RENAME application-pothos-flow.png COMPONENT pothos_freedesktop)
    endforeach()
endif ()

if (POTHOS_BASE_PACKAGE STREQUAL "")
    return()
endif ()

########################################################################
# Private libraries: install them at their path under the prefix
########################################################################
foreach(dir IN LISTS POTHOS_BASE_PACKAGE_PRIVATE_LIBDIRS)
    cmake_path(IS_PREFIX CMAKE_INSTALL_PREFIX "${dir}" NORMALIZE under_prefix)
    if (NOT IS_ABSOLUTE "${dir}" OR NOT under_prefix OR NOT IS_DIRECTORY "${dir}")
        message(FATAL_ERROR "PothosBase: POTHOS_BASE_PACKAGE_PRIVATE_LIBDIRS: ${dir} "
            "is not an existing absolute dir under ${CMAKE_INSTALL_PREFIX}")
    endif ()
    file(RELATIVE_PATH rel_dir "${CMAKE_INSTALL_PREFIX}" "${dir}")
    #the libraries and their soname links; not the link for the linker (.so)
    install(DIRECTORY "${dir}/" DESTINATION "${rel_dir}"
        USE_SOURCE_PERMISSIONS
        FILES_MATCHING PATTERN "*.so.*"
        PATTERN "cmake" EXCLUDE PATTERN "pkgconfig" EXCLUDE)
endforeach()

########################################################################
# CPack: the settings of all packages
########################################################################
pothos_base_changelog_version(pothos_base_version "${PROJECT_SOURCE_DIR}")
pothos_base_changelog_version(pothos_base_core_version "${pothos_base_core_dir}")

set(CPACK_GENERATOR DEB)
set(CPACK_PACKAGE_VENDOR "Pothos")
set(CPACK_PACKAGE_CONTACT "Mark Vinokurov <markvnkrv@gmail.com>")
set(CPACK_PACKAGE_HOMEPAGE_URL "https://github.com/markvin/PothosBase")
set(CPACK_PACKAGING_INSTALL_PREFIX "${CMAKE_INSTALL_PREFIX}")
set(CPACK_STRIP_FILES ON)
set(CPACK_DEBIAN_FILE_NAME DEB-DEFAULT)
set(CPACK_DEBIAN_PACKAGE_RELEASE "${POTHOS_BASE_PACKAGE_RELEASE}")
set(CPACK_DEBIAN_PACKAGE_SECTION "science")
set(CPACK_DEBIAN_PACKAGE_SHLIBDEPS ON)
#the libraries of the build tree (libPothos for the toolkit packages) and
#the private libraries: dpkg-shlibdeps finds them here
set(CPACK_DEBIAN_PACKAGE_SHLIBDEPS_PRIVATE_DIRS
    "${PROJECT_BINARY_DIR}/core/lib" ${POTHOS_BASE_PACKAGE_PRIVATE_LIBDIRS})
#the run-time compiler of the core (Pothos::Util::Compiler) is the compiler
#of the build, with its path in the binaries: the package depends on its
#package when its name is a Debian package name (apt does not install the
#Recommends of a local .deb file)
set(pothos_base_compiler_depends "")
get_filename_component(compiler_name "${CMAKE_CXX_COMPILER}" NAME)
if (CMAKE_CXX_COMPILER_ID STREQUAL "GNU" AND compiler_name MATCHES "^g\\+\\+-[0-9]+$")
    set(pothos_base_compiler_depends "${compiler_name}")
endif ()
#miniaudio of audio loads the ALSA library at run time
set(pothos_base_audio_recommends "libasound2t64 | libasound2")
#the Pothos 0.7 packages of Debian and Ubuntu have the same files
set(pothos_base_old_packages "libpothos-dev, pothos-util, pothos-flow")

set(pothos_base_summary_core "Pothos data-flow framework: library, PothosUtil and headers")
set(pothos_base_summary_blocks "Pothos blocks: stream, file, network, event and test blocks")
set(pothos_base_summary_comms "Pothos blocks: DSP and communications")
set(pothos_base_summary_widgets "Pothos blocks: Qt 6 control widgets")
set(pothos_base_summary_soapy "Pothos blocks: SDR devices on SoapySDR")
set(pothos_base_summary_plotters "Pothos blocks: Qt 6 and Qwt plotters")
set(pothos_base_summary_flow "Pothos Flow: the graphical designer of Pothos")
set(pothos_base_summary_audio "Pothos blocks: audio source and sink on miniaudio")

if (POTHOS_BASE_PACKAGE STREQUAL "single")
    ####################################################################
    # One package with all repositories
    ####################################################################
    set(CPACK_PACKAGE_NAME pothos-base)
    set(CPACK_PACKAGE_VERSION "${pothos_base_version}")
    set(CPACK_PACKAGE_DESCRIPTION_SUMMARY "Pothos data-flow framework with its toolkits")
    set(description "The Pothos core ${pothos_base_core_version} and its toolkits:")
    foreach(repo core ${POTHOS_BASE_TOOLKITS})
        string(APPEND description "\n - ${repo}: ${pothos_base_description_${repo}}")
    endforeach()
    set(CPACK_DEBIAN_PACKAGE_DESCRIPTION "${description}")
    set(CPACK_DEBIAN_PACKAGE_PROVIDES "pothos (= ${pothos_base_core_version})")
    set(split_names "pothos-core")
    foreach(toolkit IN LISTS pothos_base_all_toolkits)
        string(APPEND split_names ", pothos-${toolkit}")
    endforeach()
    set(CPACK_DEBIAN_PACKAGE_CONFLICTS "${pothos_base_old_packages}, ${split_names}")
    set(CPACK_DEBIAN_PACKAGE_REPLACES "${pothos_base_old_packages}, ${split_names}")
    set(CPACK_DEBIAN_PACKAGE_DEPENDS "${pothos_base_compiler_depends}")
    set(recommends)
    if (POTHOS_BASE_WITH_AUDIO)
        list(APPEND recommends "${pothos_base_audio_recommends}")
    endif ()
    list(JOIN recommends ", " CPACK_DEBIAN_PACKAGE_RECOMMENDS)
    pothos_base_package_copyright(pothos-base pothos_doc)
    include(CPack)
    return()
endif ()

########################################################################
# One package for each repository. CPackConfig.cmake (`cpack`, target
# package) gives pothos-core; CPackConfig-<toolkit>.cmake gives the
# package of a toolkit; the target pothos_base_packages runs cpack with
# all of them.
########################################################################
set(CPACK_PACKAGE_NAME pothos-core)
set(CPACK_PACKAGE_VERSION "${pothos_base_core_version}")
set(CPACK_PACKAGE_DESCRIPTION_SUMMARY "${pothos_base_summary_core}")
set(CPACK_DEBIAN_PACKAGE_DESCRIPTION "${pothos_base_summary_core}")
#the install script of the core, then the copyright file of the package
#(the component pothos_doc_core of PothosBase)
pothos_base_package_copyright(pothos-core pothos_doc_core)
set(CPACK_INSTALL_CMAKE_PROJECTS
    "${PROJECT_BINARY_DIR}/core;core;ALL;/;${PROJECT_BINARY_DIR};PothosBase;pothos_doc_core;/")
set(CPACK_DEBIAN_PACKAGE_PROVIDES "pothos (= ${pothos_base_core_version})")
set(CPACK_DEBIAN_PACKAGE_CONFLICTS "${pothos_base_old_packages}, pothos-base")
set(CPACK_DEBIAN_PACKAGE_REPLACES "libpothos-dev, pothos-util")
set(CPACK_DEBIAN_PACKAGE_DEPENDS "${pothos_base_compiler_depends}")
include(CPack)

#the toolkits that a toolkit needs at run time, and the toolkits that its
#self-tests use (CMakeLists.txt tells why the build needs them)
set(pothos_base_package_depends_plotters comms)
set(pothos_base_package_recommends_comms blocks)
set(pothos_base_package_recommends_soapy blocks)
set(pothos_base_package_recommends_plotters blocks)
set(pothos_base_package_recommends_audio blocks)

set(pothos_base_package_configs "${PROJECT_BINARY_DIR}/CPackConfig.cmake")
foreach(toolkit IN LISTS POTHOS_BASE_TOOLKITS)
    pothos_base_changelog_version(PACKAGE_VERSION "${pothos_base_${toolkit}_dir}")
    set(PACKAGE_NAME "pothos-${toolkit}")
    set(PACKAGE_SUMMARY "${pothos_base_summary_${toolkit}}")
    #the install script of the toolkit, then the copyright file of the
    #package; the package of flow also takes the desktop files of PothosBase
    set(PACKAGE_PROJECT "${PROJECT_BINARY_DIR}/${toolkit};${toolkit};ALL;/")
    pothos_base_package_copyright("${PACKAGE_NAME}" "pothos_doc_${toolkit}")
    string(APPEND PACKAGE_PROJECT ";${PROJECT_BINARY_DIR};PothosBase;pothos_doc_${toolkit};/")
    if (toolkit STREQUAL "flow" AND pothos_base_freedesktop)
        string(APPEND PACKAGE_PROJECT ";${PROJECT_BINARY_DIR};PothosBase;pothos_freedesktop;/")
    endif ()
    #the package depends on pothos-core and on the toolkits that it needs at
    #run time, all with the versions of this build
    set(PACKAGE_DEPENDS "pothos-core (= ${pothos_base_core_version}-${POTHOS_BASE_PACKAGE_RELEASE})")
    foreach(dep IN LISTS pothos_base_package_depends_${toolkit})
        pothos_base_changelog_version(dep_version "${pothos_base_${dep}_dir}")
        list(APPEND PACKAGE_DEPENDS "pothos-${dep} (= ${dep_version}-${POTHOS_BASE_PACKAGE_RELEASE})")
    endforeach()
    list(JOIN PACKAGE_DEPENDS ", " PACKAGE_DEPENDS)
    #the package recommends the toolkits that its self-tests use
    set(PACKAGE_RECOMMENDS)
    foreach(rec IN LISTS pothos_base_package_recommends_${toolkit})
        list(APPEND PACKAGE_RECOMMENDS "pothos-${rec}")
    endforeach()
    if (toolkit STREQUAL "audio")
        list(APPEND PACKAGE_RECOMMENDS "${pothos_base_audio_recommends}")
    endif ()
    list(JOIN PACKAGE_RECOMMENDS ", " PACKAGE_RECOMMENDS)
    set(config "${PROJECT_BINARY_DIR}/CPackConfig-${toolkit}.cmake")
    configure_file("${PROJECT_SOURCE_DIR}/cmake/PothosBaseCPackConfig.cmake.in" "${config}" @ONLY)
    list(APPEND pothos_base_package_configs "${config}")
endforeach()

set(cpack_commands)
foreach(config IN LISTS pothos_base_package_configs)
    list(APPEND cpack_commands COMMAND ${CMAKE_CPACK_COMMAND} --config "${config}")
endforeach()
add_custom_target(pothos_base_packages
    ${cpack_commands}
    WORKING_DIRECTORY "${PROJECT_BINARY_DIR}"
    COMMENT "CPack: one Debian package for each repository"
    VERBATIM)
