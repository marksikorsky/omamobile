#!/bin/sh
set -e
O=/out; B=/work/build-tfp-ext; M=/tmp/mod; mkdir -p $M
cd /work/src/wt-tele
cp drivers/power/supply/max77779_battery.c $M/
cd $M; git apply -p4 /out/max77779_battery-for-tfp-tree.patch
echo 'obj-m += max77779_battery.o' > Kbuild
export PATH=/work/downloads/clang-r596125/tree/bin:$PATH
make -C $B M=$M ARCH=arm64 LLVM=1 KBUILD_MODPOST_WARN=1 modules -j4 2>&1 | tail -20
cp $M/max77779_battery.ko $M/max77779_battery.c $O/
modinfo $O/max77779_battery.ko | grep -E "vermagic|srcversion|name"
sha256sum $O/max77779_battery.ko
echo BUILD-DONE
