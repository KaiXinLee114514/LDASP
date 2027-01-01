#!/bin/bash
# LKAndroid: set up a LineageOS 20 source tree for Xiaomi Mi 6 (sagit).
#
# Usage: ./scripts/setup_repo.sh [DEST]   (default: ~/lkandroid/los20)
#
# Requires `repo` (https://mirrors.ustc.edu.cn/aosp/git-repo/repo or
# https://storage.googleapis.com/git-repo-downloads/repo) on PATH.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
DEST="${1:-$HOME/lkandroid/los20}"
REPO_URL="https://mirrors.ustc.edu.cn/aosp/git-repo/repo"

if ! command -v repo >/dev/null 2>&1; then
    echo "repo not found; installing launcher to ~/.local/bin/repo ..."
    mkdir -p "$HOME/.local/bin"
    # Try USTC mirror first (browser? no—plain curl), fall back to Google.
    curl -fsSL --proxy "${https_proxy:-}" "$REPO_URL" -o "$HOME/.local/bin/repo" \
        || curl -fsSL -o "$HOME/.local/bin/repo" https://storage.googleapis.com/git-repo-downloads/repo
    chmod +x "$HOME/.local/bin/repo"
    export PATH="$HOME/.local/bin:$PATH"
fi

# Proxy defaults: git/HTTPS through local mihomo, AOSP mirror direct.
: "${https_proxy:=http://127.0.0.1:7890}"
: "${http_proxy:=http://127.0.0.1:7890}"
export https_proxy http_proxy
export no_proxy="${no_proxy:+$no_proxy,}mirrors.ustc.edu.cn"

mkdir -p "$DEST"
cd "$DEST"

if [ ! -d .repo ]; then
    echo ">>> repo init (LineageOS 20)"
    repo init -u https://github.com/LineageOS/android.git -b lineage-20.0 --git-lfs --depth=1
fi

mkdir -p .repo/local_manifests
cp -f "$HERE/../manifest/lk_sagit.xml" .repo/local_manifests/lk_sagit.xml

echo ">>> repo sync"
for attempt in 1 2 3 4 5; do
    echo "=== sync attempt $attempt ($(date +%H:%M:%S)) ==="
    if repo sync -c -j4 --no-clone-bundle --no-tags --force-sync; then
        break
    fi
    if [ "$attempt" = 5 ]; then
        echo "sync failed after 5 attempts" >&2
        exit 1
    fi
    sleep 15
done

echo ">>> install vendor/lkandroid"
rm -rf vendor/lkandroid
mkdir -p vendor
cp -a "$HERE/../vendor/lkandroid" vendor/lkandroid

echo ">>> source tree ready: $DEST"
echo "Next: ./scripts/build_linuxroot.sh (twice), ./scripts/fetch_magisk.sh, ./scripts/apply_patches.sh, ./scripts/build.sh"
