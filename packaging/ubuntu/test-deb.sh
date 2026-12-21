#!/bin/bash
########################################################################
# Install the Debian packages of build-deb.sh in a clean Ubuntu container
# and check them: every module loads, and the self-tests of the core and
# the toolkits pass from /usr.
#
#   packaging/ubuntu/test-deb.sh <dir with the .deb files>
#
# Run it as root in a clean container of the same Ubuntu release as the
# build. On 22.04 it adds the PPA ubuntu-toolchain-r/test (libstdc++6 of
# GCC 14), as a user must do.
########################################################################
set -euo pipefail

DEBS=$(realpath "${1:?usage: test-deb.sh <dir with the .deb files>}")
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
. /etc/os-release
export DEBIAN_FRONTEND=noninteractive

apt-get update
apt-get install -y --no-install-recommends ca-certificates curl gpg
if [ "$VERSION_CODENAME" = jammy ]; then
    #the same PPA setup as the build
    source <(sed -n '/^TOOLCHAIN_PPA_KEYS=/p; /^add_toolchain_ppa()/,/^}/p' "$HERE/build-deb.sh")
    add_toolchain_ppa
fi
apt-get install -y "$DEBS"/*.deb

#the toolkits of the packages
toolkits=()
for deb in "$DEBS"/*.deb; do
    pkg=$(dpkg-deb -f "$deb" Package)
    #the files of a package are under /usr only, and it has its copyright file
    files=$(dpkg-deb -c "$deb" | awk '{print $6}' | sed 's|^\./||')
    outside=$(echo "$files" | grep -v -E '^usr/' || true)
    if [ -n "$outside" ]; then
        echo "test-deb: $pkg has files outside /usr:" >&2
        echo "$outside" >&2
        exit 1
    fi
    if ! echo "$files" | grep -q -x "usr/share/doc/$pkg/copyright"; then
        echo "test-deb: $pkg has no /usr/share/doc/$pkg/copyright" >&2
        exit 1
    fi
    case "$pkg" in
    pothos-base) toolkits=(blocks comms widgets soapy plotters audio) ;;
    pothos-core) ;;
    pothos-flow) ;;
    pothos-*) toolkits+=("${pkg#pothos-}") ;;
    esac
done
echo "test-deb: toolkits ${toolkits[*]}"

#the temporary HOME isolates the user dirs (an empty XDG_*_HOME gives a
#dir in the current dir, thus these variables are not set), no display,
#no sound card, only the installed modules
export HOME=$(mktemp -d)
unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME
export QT_QPA_PLATFORM=offscreen POTHOS_AUDIO_BACKEND=null
unset POTHOS_PLUGIN_PATH POTHOS_ROOT

PothosUtil --system-info
#the module dir of the core: <libdir>/Pothos/modules<ABI>
modules_dir=$(find /usr/lib -maxdepth 4 -type d -path '*/Pothos/modules*' -name 'modules*')
if [ "$(echo "$modules_dir" | wc -l)" != 1 ] || [ -z "$modules_dir" ]; then
    echo "test-deb: not one module dir: $modules_dir" >&2
    exit 1
fi
#every module loads: those of the toolkits with self-tests, and those of
#flow (an application without self-tests)
module_toolkits=("${toolkits[@]}")
if command -v PothosFlow > /dev/null; then
    module_toolkits+=(flow)
fi
for toolkit in "${module_toolkits[@]}"; do
    found=0
    for module in "$modules_dir/$toolkit"/*.so; do
        [ -e "$module" ] || continue
        found=1
        PothosUtil --load-module="$module"
    done
    if [ $found = 0 ]; then
        echo "test-deb: no modules of $toolkit in $modules_dir" >&2
        exit 1
    fi
done

#pipefail: a failed PothosUtil stops the script here
log=$(mktemp)
PothosUtil --self-tests 2>&1 | tee "$log"
for toolkit in "${toolkits[@]}"; do
    if ! grep -q "Testing /$toolkit/tests/" "$log"; then
        echo "test-deb: no self-tests under /$toolkit/tests" >&2
        exit 1
    fi
done
if command -v PothosFlow > /dev/null; then
    test -f /usr/share/applications/pothos-flow.desktop
fi
echo "test-deb: OK"
