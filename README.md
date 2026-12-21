# PothosBase

PothosBase is the aggregate build of the Pothos core and its toolkits.
The core and each toolkit are git submodules on their `pothos2` branches.
One CMake tree builds them with `add_subdirectory`. One `ctest` installs
everything into one stage prefix and runs all self-tests from it.

Use PothosBase for development: a change of the core is checked against
the real toolkits, and a debugger steps from a block into the core. A
user of a toolkit builds it against an installed core, as the README of
the toolkit tells. PothosBase does not replace that build.

| Directory | Repository | Branch |
|---|---|---|
| `core/` | https://github.com/markvin/PothosCore | `pothos2` |
| `blocks/` | https://github.com/markvin/PothosBlocks | `pothos2` |
| `comms/` | https://github.com/markvin/PothosComms | `pothos2` |
| `widgets/` | https://github.com/markvin/PothosWidgets | `pothos2` |
| `soapy/` | https://github.com/markvin/PothosSoapy | `pothos2` |
| `plotters/` | https://github.com/markvin/PothosPlotters | `pothos2` |
| `flow/` | https://github.com/markvin/PothosFlow | `pothos2` |
| `audio/` | https://github.com/markvin/PothosAudio | `pothos2` |

The submodule commits in `main` are a set that builds and passes the
tests. CI checks this for each change.

## Clone

```sh
git clone --recurse-submodules https://github.com/markvin/PothosBase.git
```

For the release 2.0.0 of the core (the toolkits of the same release),
clone the tag `pothos-base-0.1.0`:

```sh
git clone --recurse-submodules --branch pothos-base-0.1.0 https://github.com/markvin/PothosBase.git
```

If you cloned without `--recurse-submodules`, run
`git submodule update --init`. Configure stops with this command when a
submodule is missing.

## Dependencies

The dependencies of all repositories (nlohmann_json, Asio, xsimd, Qt 6
for widgets, plotters and flow, SoapySDR for soapy, Qwt for plotters) come from
`find_package`. audio has a copy of miniaudio and needs no audio packages. Use one of
these two methods:

- System packages. Arch: `pacman -S asio nlohmann-json xsimd qt6-base soapysdr qwt`.
- Conan 2:

  ```sh
  conan install . --output-folder=build/conan -s build_type=Debug -s compiler.cppstd=23 --build=missing
  ```

  Then give `-DCMAKE_TOOLCHAIN_FILE=build/conan/conan_toolchain.cmake`
  to CMake. `conanfile.txt` contains the same versions as the
  `conanfile.txt` of each submodule.

Qt 6 (6.5 or higher) is not a Conan package. Install it from the system
packages or with the Qt installer. When Qt is not in a default location of
the system, add its prefix to `CMAKE_PREFIX_PATH`. When Qt 6 is missing,
configure stops with an error; `-DPOTHOS_BASE_WITH_WIDGETS=OFF`,
`-DPOTHOS_BASE_WITH_PLOTTERS=OFF` and `-DPOTHOS_BASE_WITH_FLOW=OFF` build
without widgets, plotters and flow.

SoapySDR (0.8 or higher) is not a Conan package. Install it from the
system packages, or build it from the source
(https://github.com/pothosware/SoapySDR) and add its install prefix to
`CMAKE_PREFIX_PATH`. When SoapySDR is missing, configure stops with an
error; `-DPOTHOS_BASE_WITH_SOAPY=OFF` builds without soapy.

Qwt (6.3 or higher, built for Qt 6) is not a Conan package. Install it
from the system packages, or build it from the source
(https://qwt.sourceforge.io) with the `qmake` of your Qt 6 and add its
install prefix to `CMAKE_PREFIX_PATH`. When Qwt is missing, or it is built
for Qt 5, configure stops with an error; `-DPOTHOS_BASE_WITH_PLOTTERS=OFF`
builds without plotters.

## Build

```sh
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Debug
cmake --build build
```

Options:

- `POTHOS_BASE_WITH_<TOOLKIT>` (default ON): build the toolkit, for
  example `POTHOS_BASE_WITH_BLOCKS`. The comms, soapy, plotters, flow and
  audio tests need blocks: with the tests on, one of them without blocks is a
  configure error. Plotters needs comms (the plotters use
  `/comms/wave_trigger`): plotters without comms is a configure error.
  Widgets needs Qt 6. Soapy needs SoapySDR. Plotters needs Qt 6 and Qwt.
  Flow needs Qt 6.
- `POTHOS_BASE_<NAME>_DIR`: the source directory of a repository
  (default: its submodule). Refer to "Local clones".
- `POTHOS_BASE_WARNINGS_AS_ERRORS` (default OFF): treat compiler warnings
  as errors in all repositories (GCC and Clang).
- `POTHOS_BASE_BUILD_TESTS` (default ON at the top level).

`build/compile_commands.json` contains the sources of all repositories
(clangd finds it there).

## Test

```sh
ctest --test-dir build --output-on-failure
```

The tests:

1. `base.stage` installs the whole tree into `build/stage`.
2. `base.modules` loads each module of the stage prefix. A module that
   does not load fails this test.
3. `base.selftests` runs all self-tests of the core and the toolkits from
   the stage prefix. All modules must come from the stage prefix
   (`POTHOS_PLUGIN_PATH` is not used). Each toolkit must give at least one
   self-test (flow is an application without self-tests: it has
   `base.flow`). The widgets and plotters tests need no display: the test
   runner sets `QT_QPA_PLATFORM=offscreen` when it is not set. The soapy
   tests need no SDR hardware:
   they use a SoapySDR test driver of soapy. The audio tests need no
   sound card: the test runner sets `POTHOS_AUDIO_BACKEND=null` (the null
   backend of miniaudio) when it is not set.
4. `base.flow` runs the smoke test of flow (`PothosFlowSmokeTest`) from
   the stage prefix: the main window, the block cache, Help → About, the
   message window and the exit, with the Qt platform `offscreen`. The
   main window starts a Pothos server on the fixed locator port, thus the
   test has the CTest resource lock `pothos_locator_port`.

To run one self-test, run this command after `base.stage`:

```sh
cmake -DPREFIX=build/stage -DTEST_HOME_DIR=build/test-home -DBINDIR=bin -DLIBDIR=lib \
  -DCORE_DIR=core -DTOOLKITS=blocks -DMODE=selftests \
  -DTEST_PATH=/blocks/tests/test_copier_domain_crossing -P cmake/PothosBaseSelfTests.cmake
```

The checks of PothosBase itself are `cmake -P` scripts in `tests/`
(`configure_checks.cmake`, `runner_checks.cmake`). Each script tells its
arguments in its first comment.

## Debug

1. Build with `CMAKE_BUILD_TYPE=Debug`.
2. Run `ctest --test-dir build -R base.stage` to fill the stage prefix.
3. In a bash or zsh shell, run `source build/pothos-env.sh`. In
   PowerShell, run `. build/pothos-env.ps1`.
4. Run `PothosUtil` of the stage prefix under the debugger:

   ```sh
   gdb --args PothosUtil --self-test1 /blocks/tests/test_copier_domain_crossing
   ```

The environment file sets `POTHOS_ROOT` to the stage prefix, adds its
`bin` to `PATH` and its library dir to the library path, and unsets
`POTHOS_PLUGIN_PATH`. It does not change your user data dirs.

## Local clones

You can build your own clones in place of the submodules. Then you edit
in the usual clones and check them together.

1. Configure with the `_DIR` option of each clone that you change:

   ```sh
   cmake -S . -B build -DPOTHOS_BASE_CORE_DIR=$HOME/Projects/PothosCore \
     -DPOTHOS_BASE_BLOCKS_DIR=$HOME/Projects/PothosBlocks
   ```

2. Edit, build and test in this build directory.
3. Merge the changes in the repositories of the clones.
4. Move the submodule pointers (refer to the next section).

Configure prints the path and `git describe` of each clone, and one
warning: this build is not the fixed set of the submodule pointers. Only a
build without `_DIR` options proves that set. To go back to a submodule,
remove the option: `cmake -B build -UPOTHOS_BASE_CORE_DIR`.

## Update of the submodule pointers

1. Merge the change into the `pothos2` branch of the submodule
   repository.
2. In PothosBase, run `git submodule update --remote <name>`.
3. Build and run the tests locally, or open a PR and let CI do it.
4. Merge the PR into `main`.

A change that needs the core and a toolkit together uses this order:
merge the core change, then the toolkit change, then one PothosBase PR
that moves both pointers.

## Add a toolkit

Add a toolkit after its port to the pothos2 core:

1. Run `git submodule add -b pothos2 <URL> <name>`.
2. Add its name to `pothos_base_all_toolkits` in `CMakeLists.txt`, after
   the toolkits that its tests need.
3. Add its `warnings as errors` option to the forward list in
   `CMakeLists.txt`.
4. Add its name to `-DTOOLKITS=` of the "Runner checks" step in
   `.github/workflows/ci.yml` (not for an application without self-tests,
   for example flow).
5. Add its Conan requirements to `conanfile.txt` (the same versions).
6. Run the build, `ctest` and `tests/configure_checks.cmake`.

## Packages

PothosBase makes binary packages of the core and the toolkits. CI builds
them for each change (the artifacts of the jobs `deb` and
`arch-package`).

### Debian packages (Ubuntu)

CPack makes the Debian packages (`cmake/PothosBasePackage.cmake`):

- `-DPOTHOS_BASE_PACKAGE=single`: one package `pothos-base` with all
  repositories of the build. Run `cpack` in the build dir.
- `-DPOTHOS_BASE_PACKAGE=split`: one package for each repository
  (`pothos-core`, `pothos-blocks`, ...), each with the version of its
  `Changelog.txt`. A toolkit package depends on `pothos-core` and on the
  toolkits that it needs at run time (for example `pothos-plotters` needs
  `pothos-comms`), all with the versions of the build. It recommends the
  toolkits that its self-tests use. Run
  `cmake --build build --target pothos_base_packages`.
- `-DPOTHOS_BASE_INSTALL_FREEDESKTOP=ON` installs the menu launcher, the
  MIME type and the icons of PothosFlow into `share/applications`,
  `share/mime` and `share/icons`. With split packages, the package
  `pothos-flow` holds these files.
- `-DPOTHOS_BASE_PACKAGE_PRIVATE_LIBDIRS=<dirs>` (with `single`): dirs
  under the install prefix whose shared libraries go into the package (a
  library that the distribution does not have). The split packages get
  their libraries from the packages of the distribution.

The packages put the libraries into `/usr/lib/<triplet>`, as the packages
of Ubuntu do, and each has its copyright file. `dpkg-shlibdeps` gives the
dependencies on the system libraries. The core uses the compiler of the
build to compile C++ code at run time (`Pothos::Util::Compiler`): the
core package depends on its package (for example `g++-14`), because apt
does not install the `Recommends` of a local `.deb` file on Ubuntu 26.04.
`packaging/ubuntu/build-deb.sh <output dir>` builds the packages in a
clean Ubuntu container (as root, from a tree with the submodules):

| Ubuntu | Packages | Notes |
|---|---|---|
| 22.04 | `pothos-core`, `pothos-blocks`, `pothos-comms`, `pothos-soapy`, `pothos-audio` | No Qt (Qt 6.2 is too old). GCC 14 from the PPA `ubuntu-toolchain-r/test`. |
| 26.04 | `pothos-base` | All toolkits and PothosFlow, Qt 6 of the system, a private Qwt 6.3 for Qt 6 in `/usr/lib/<triplet>/pothos/qwt`. |

Install on Ubuntu 22.04 (the packages need `libstdc++6` of GCC 14 from
the PPA):

```sh
sudo add-apt-repository ppa:ubuntu-toolchain-r/test
sudo apt install ./pothos-core_*.deb ./pothos-blocks_*.deb ./pothos-comms_*.deb \
  ./pothos-soapy_*.deb ./pothos-audio_*.deb
```

Install on Ubuntu 26.04:

```sh
sudo apt install ./pothos-base_*.deb
```

`packaging/ubuntu/test-deb.sh <dir>` installs the packages in a clean
container and runs the module and self-test checks from `/usr` (CI job
`deb-test`).

### Arch Linux

`packaging/arch/PKGBUILD` builds the package `pothos-base` from the tag
`pothos-base-$pkgver` with its submodules, with the system packages.
`check()` runs the tests of PothosBase.

```sh
cd packaging/arch
makepkg -si
```

`makepkg` also makes the package `pothos-base-debug` with the debug
symbols (the option `debug` of makepkg); `makepkg -si` installs it too.
CI builds the PKGBUILD from the commit under test, not from the tag.

## License

The repositories in the submodules have their own licenses. The files of
PothosBase have the Boost Software License 1.0, the same as Pothos.
