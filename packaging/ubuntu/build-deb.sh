#!/bin/bash
########################################################################
# Build the Debian packages of PothosBase on Ubuntu with CPack.
#
# Run it as root in a clean Ubuntu container, from a source tree with the
# submodules:
#   packaging/ubuntu/build-deb.sh <output dir>
#
# Ubuntu 22.04 (jammy): one package for each repository without Qt:
#   pothos-core, pothos-blocks, pothos-comms, pothos-soapy, pothos-audio.
#   GCC 14 comes from the PPA ubuntu-toolchain-r/test: the packages depend
#   on its libstdc++6 (>= 14).
# Ubuntu 26.04 (resolute): one package pothos-base with all toolkits, Qt 6
#   of the system and a private Qwt 6.3 for Qt 6 (Ubuntu has only a Qwt for
#   Qt 5) in /usr/lib/<triplet>/pothos/qwt.
#
# Both: CMake from pip (jammy has 3.22), asio, xsimd and nlohmann_json from
# Conan (the versions of Ubuntu are too old; header-only, thus no run-time
# dependency). The libraries of the packages go into /usr/lib/<triplet>, as
# the libraries of the packages of Ubuntu do. BUILD_DIR (default: build/deb
# in the source tree) is the build dir.
########################################################################
set -euo pipefail

SRC=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
OUT=$(realpath -m "${1:?usage: build-deb.sh <output dir>}")
BUILD=$(realpath -m "${BUILD_DIR:-$SRC/build/deb}")
TOOLS=/opt/pothos-build-tools

#Qwt for Qt 6: the release archive (the same as the CI of plotters)
QWT_VERSION=6.3.0
QWT_SHA256=dcb085896c28aaec5518cbc08c0ee2b4e60ada7ac929d82639f6189851a6129a

#the keys of the PPA ubuntu-toolchain-r/test (full fingerprints)
TOOLCHAIN_PPA_KEYS="C8EC952E2A0E1FBDC5090F6A2C277A0A352154E5 60C317803A41BA51845E371A1E9377A2BA9EF27F"

. /etc/os-release
export DEBIAN_FRONTEND=noninteractive

#add_toolchain_ppa: the PPA ubuntu-toolchain-r/test with its keys checked
#by fingerprint (add-apt-repository needs the Launchpad API)
add_toolchain_ppa() {
    local keyring=/usr/share/keyrings/ubuntu-toolchain-r.gpg tmp
    tmp=$(mktemp -d)
    for fpr in $TOOLCHAIN_PPA_KEYS; do
        curl -fsSL --retry 3 "https://keyserver.ubuntu.com/pks/lookup?op=get&search=0x$fpr" >> "$tmp/keys.asc"
    done
    for fpr in $TOOLCHAIN_PPA_KEYS; do
        if ! gpg --show-keys --with-colons "$tmp/keys.asc" | grep -q "^fpr:*$fpr:"; then
            echo "build-deb: the key $fpr of the toolchain PPA is missing" >&2
            exit 1
        fi
    done
    gpg --dearmor < "$tmp/keys.asc" > "$keyring"
    rm -rf "$tmp"
    echo "deb [signed-by=$keyring] https://ppa.launchpadcontent.net/ubuntu-toolchain-r/test/ubuntu $VERSION_CODENAME main" \
        > /etc/apt/sources.list.d/ubuntu-toolchain-r.list
    apt-get update
}

#build_qwt <prefix>: Qwt with the qmake of the Qt 6 of the system, only
#the library (no designer plugin, examples, polar plots, SVG, OpenGL)
build_qwt() {
    local prefix=$1 tmp
    tmp=$(mktemp -d)
    curl -fsSL --retry 3 -o "$tmp/qwt.tar.bz2" \
        "https://downloads.sourceforge.net/project/qwt/qwt/$QWT_VERSION/qwt-$QWT_VERSION.tar.bz2"
    echo "$QWT_SHA256  $tmp/qwt.tar.bz2" | sha256sum -c -
    tar -xjf "$tmp/qwt.tar.bz2" -C "$tmp"
    (
        cd "$tmp/qwt-$QWT_VERSION"
        #qwtconfig.pri uses the prefix at once: replace the line
        sed -i -E "s|^([[:space:]]*QWT_INSTALL_PREFIX[[:space:]]*=).*|\1 $prefix|" qwtconfig.pri
        echo "QWT_CONFIG -= QwtPolar QwtSvg QwtOpenGL QwtDesigner QwtDesignerSelfContained QwtExamples QwtPlayground QwtTests QwtFramework" >> qwtconfig.pri
        printf 'CONFIG -= debug_and_release build_all debug\nCONFIG += release\n' >> qwtbuild.pri
        qmake6 -spec linux-g++ QMAKE_CC=gcc-14 QMAKE_CXX=g++-14 QMAKE_LINK=g++-14 QMAKE_LINK_SHLIB=g++-14 qwt.pro
        make -j"$(nproc)"
        make install
    )
    rm -rf "$tmp"
}

apt-get update
apt-get install -y --no-install-recommends \
    ca-certificates curl gpg bzip2 build-essential dpkg-dev file git \
    ninja-build pkg-config python3-venv libsoapysdr-dev
triplet=$(dpkg-architecture -qDEB_HOST_MULTIARCH)

cmake_args=()
case "$VERSION_CODENAME" in
jammy)
    add_toolchain_ppa
    apt-get install -y --no-install-recommends g++-14
    package=split
    target=pothos_base_packages
    cmake_args+=(
        -DPOTHOS_BASE_WITH_WIDGETS=OFF
        -DPOTHOS_BASE_WITH_PLOTTERS=OFF
        -DPOTHOS_BASE_WITH_FLOW=OFF)
    ;;
resolute)
    apt-get install -y --no-install-recommends g++-14 qt6-base-dev qt6-base-dev-tools libgl-dev
    qwt_prefix=/usr/lib/$triplet/pothos/qwt
    build_qwt "$qwt_prefix"
    package=single
    target=package
    cmake_args+=(
        -DCMAKE_PREFIX_PATH="$qwt_prefix"
        -DPOTHOS_BASE_INSTALL_FREEDESKTOP=ON
        -DPOTHOS_BASE_PACKAGE_PRIVATE_LIBDIRS="$qwt_prefix/lib")
    ;;
*)
    echo "build-deb: Ubuntu $VERSION_CODENAME is not supported (jammy, resolute)" >&2
    exit 1
    ;;
esac

python3 -m venv "$TOOLS"
"$TOOLS/bin/pip" install --quiet --retries 10 --timeout 60 "cmake>=3.25,<5" "conan>=2,<3"
export PATH="$TOOLS/bin:$PATH" CC=gcc-14 CXX=g++-14

conan profile detect --force
conan install "$SRC" --output-folder="$BUILD/conan" \
    -s build_type=Release -s compiler.cppstd=23 --build=missing \
    -c tools.cmake.cmaketoolchain:generator=Ninja \
    -c tools.cmake.cmaketoolchain:user_presets=

#the toolchain of Conan sets CMAKE_INSTALL_LIBDIR to lib: this wrapper
#includes it, then gives the libdir of Ubuntu
cat > "$BUILD/conan/ubuntu-toolchain.cmake" <<EOF
include("$BUILD/conan/conan_toolchain.cmake")
set(CMAKE_INSTALL_LIBDIR "lib/$triplet")
EOF

cmake -S "$SRC" -B "$BUILD" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX=/usr \
    -DCMAKE_TOOLCHAIN_FILE="$BUILD/conan/ubuntu-toolchain.cmake" \
    -DPOTHOS_BASE_BUILD_TESTS=OFF \
    -DPOTHOS_BASE_PACKAGE="$package" \
    "${cmake_args[@]}"
cmake --build "$BUILD"
rm -f "$BUILD"/*.deb
cmake --build "$BUILD" --target "$target"

mkdir -p "$OUT"
cp "$BUILD"/*.deb "$OUT"/
ls -l "$OUT"
