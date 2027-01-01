#!/bin/bash
# Retry-friendly repo sync for LKAndroid (LOS 20, sagit).
# -j4 keeps USTC's mirror from rate-limiting us (429 bursts with -j8).
export https_proxy=http://127.0.0.1:7890
export http_proxy=http://127.0.0.1:7890
export ALL_PROXY=socks5://127.0.0.1:7890
export no_proxy="mirrors.ustc.edu.cn"
export GIT_HTTP_LOW_SPEED_LIMIT=1000
export GIT_HTTP_LOW_SPEED_TIME=120
cd /home/kai/lkandroid/los20 || exit 1
for attempt in 1 2 3 4; do
    echo "=== sync attempt $attempt $(date +%H:%M:%S) ==="
    repo sync -c -j4 --no-clone-bundle --no-tags --force-sync
    rc=$?
    echo "SYNC_EXIT=$rc"
    if [ $rc -eq 0 ]; then
        break
    fi
    sleep 20
done
echo "ALL_DONE $(date +%H:%M:%S)"
