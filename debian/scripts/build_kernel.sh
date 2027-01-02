#!/bin/bash
# NOTE: paths default to the LDASP reference build layout; override with env vars.
# Build LOS20 kernel + bootimage for sagit with LDASP Debian kernel config.
cd ${LOS20_DIR:-/home/kai/lkandroid/los20} || exit 1
export JAVA_HOME=/usr/lib/jvm/jdk-17.0.12-oracle-x64
export PATH="$JAVA_HOME/bin:/home/kai/.local/bin:/usr/local/bin:$PATH"
export LC_ALL=C
source build/envsetup.sh
lunch lk_sagit-userdebug
export LINEAGE_BUILD=sagit
m bootimage -j8 2>&1 | tee ${LDASP_DEBIAN_DIR:-/home/kai/ldasp-debian}/logs/kernel-build.log
echo "KERNEL_BUILD_EXIT=${PIPESTATUS[0]} $(date +%H:%M:%S)"
