#!/bin/bash
# build.sh KDIR: build zuma_sleep.ko on the Mac in the komodo-build image
# against the kernel build tree the phone runs (KDIR inside the komodo-work
# volume, e.g. /work/build-tfp-ext). Output: .build/zuma_sleep.ko
# The ext tree has no Module.symvers, so modpost only warns (MODVERSIONS is
# off on the phone; vermagic must still match).
set -eu
cd "$(dirname "$0")"
K=${1:?the build tree of the running kernel, inside the komodo-work volume}
mkdir -p .build
docker run --rm --pull=never -v komodo-work:/work:ro -v "$PWD":/sp komodo-build:latest bash -ec "
    export PATH=/work/downloads/clang-r596125/tree/bin:\$PATH
    D=/tmp/zs; mkdir \$D
    cp /sp/zuma_sleep.c /sp/zuma_sleep_*.h /sp/Makefile \$D/
    make -j3 -s -C $K ARCH=arm64 LLVM=1 W=1 M=\$D KBUILD_MODPOST_WARN=1 modules
    cp \$D/zuma_sleep.ko /sp/.build/
"
modinfo -F vermagic .build/zuma_sleep.ko 2>/dev/null || strings .build/zuma_sleep.ko | grep -m1 vermagic=
shasum -a 256 .build/zuma_sleep.ko
