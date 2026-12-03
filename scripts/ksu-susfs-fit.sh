#!/usr/bin/env bash
# Apply SUSFS's KernelSU-side patch (10_enable_susfs_for_ksu.patch) to Official KernelSU.
# simonpunk's patch targets a specific KernelSU revision; when KernelSU main has moved past it,
# walk back through the commits that touched the patched files and check out the newest one the
# patch still fits (-F0, dry-run first, so nothing is ever half-applied).
#   usage: ksu-susfs-fit.sh <KernelSU dir> <patch> [max commits to try]
#   stdout (last line): "head" | "pinned <full sha>" | "none"
set -uo pipefail
KSU="$1"; PATCH="$(realpath "$2")"; MAX="${3:-80}"
cd "$KSU" || exit 1

fits() { patch -p1 -F0 --batch --dry-run < "$PATCH" > /tmp/ksu_susfs_dryrun.log 2>&1; }

if fits; then
  patch -p1 -F0 --batch < "$PATCH" > /dev/null
  echo head; exit 0
fi

# deepen if the clone is shallow
[[ -f "$(git rev-parse --git-dir)/shallow" ]] && git fetch -q --unshallow origin 2>/dev/null

mapfile -t FILES < <(sed -n 's#^+++ b/\([^[:space:]]*\).*#\1#p' "$PATCH" | sort -u)
START=$(git rev-parse HEAD)
tried=0
# Each commit that touched a patched file may be the one that broke the patch: test the tree just before it.
while read -r c; do
  (( tried++ >= MAX )) && break
  git checkout -q "${c}^" 2>/dev/null || continue
  if fits; then
    patch -p1 -F0 --batch < "$PATCH" > /dev/null
    echo "pinned $(git rev-parse HEAD)"; exit 0
  fi
done < <(git rev-list --max-count="$MAX" "$START" -- "${FILES[@]}")

git checkout -q "$START"
echo none; exit 1
