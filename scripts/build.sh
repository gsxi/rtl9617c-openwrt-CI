#!/usr/bin/env bash
# Build one RTL9617C device profile from the upstream OpenWrt source tree.
# Usage: bash scripts/build.sh <profile> [upstream_ref]
set -euo pipefail

PROFILE="${1:?Usage: build.sh <profile> [upstream_ref]}"
UPSTREAM_REF="${2:-refactor}"
UPSTREAM_URL="${UPSTREAM_URL:-https://github.com/lyq1996/rtl9617c-openwrt.git}"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC_DIR="${BUILD_DIR:-$ROOT/openwrt}"
SEED="$ROOT/configs/devices/${PROFILE}.seed"

if [[ ! -f "$SEED" ]]; then
  echo "Missing device seed: $SEED" >&2
  exit 1
fi

if [[ ! -d "$SRC_DIR/.git" ]]; then
  echo "Cloning upstream: $UPSTREAM_URL @ $UPSTREAM_REF"
  git clone --depth 1 --branch "$UPSTREAM_REF" "$UPSTREAM_URL" "$SRC_DIR"
else
  echo "Updating existing checkout to: $UPSTREAM_REF"
  git -C "$SRC_DIR" fetch --depth 1 origin "$UPSTREAM_REF"
  git -C "$SRC_DIR" checkout --detach FETCH_HEAD
fi

echo "Upstream commit: $(git -C "$SRC_DIR" rev-parse HEAD)"

# .config = common options + device profile
cat "$ROOT/configs/common.seed" "$SEED" > "$SRC_DIR/.config"

# Extra patches: relative paths under patches/ mirror the upstream source tree
if [[ -d "$ROOT/patches" ]]; then
  while IFS= read -r -d '' patch; do
    rel="${patch#"$ROOT/patches/"}"
    mkdir -p "$SRC_DIR/$(dirname "$rel")"
    cp "$patch" "$SRC_DIR/$rel"
    echo "Applied patch file: $rel"
  done < <(find "$ROOT/patches" -type f ! -name 'README.md' -print0)
fi

cd "$SRC_DIR"

./scripts/feeds update -a
./scripts/feeds install -a

make defconfig
make -j"$(nproc)" download || make -j1 download
make -j"$(nproc)" || make -j1 V=s

echo "Build finished: $SRC_DIR/bin/targets/rtl9617c/generic"
