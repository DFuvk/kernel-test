#!/usr/bin/env bash
# Linux 5.10.276 (fe7a45108120 "fs/stat.c: avoid harmless garbage value problem in vfs_statx_path()")
# adds an error check right after vfs_getattr() in vfs_statx(). That is the exact context the SUSFS
# fs/stat.c hunk expects, so the SUSFS patch fails on 5.10.276+.
#   statx-fix.sh lift     -> remove the check (tree looks like 5.10.275 for SUSFS); prints "lifted" or "absent"
#   statx-fix.sh restore  -> put the check back on top of whatever SUSFS did to vfs_statx()
# Run from the kernel tree root.
set -euo pipefail
F=fs/stat.c
PATCH="$(dirname "$(realpath "$0")")/../patches/upstream/fs-stat-vfs_statx-out_path.patch"

case "${1:-}" in
  lift)
    if patch -p1 -R -F0 --batch --dry-run -s < "$PATCH" > /dev/null 2>&1; then
      patch -p1 -R -F0 --batch -s --no-backup-if-mismatch < "$PATCH"
      echo lifted
    else
      echo absent
    fi
    ;;
  restore)
    awk '
      /^(static )?int vfs_statx\(/            { in_fn = 1 }
      in_fn && !got_call && /^\terror = vfs_getattr\(&path, stat, request_mask, flags\);$/ {
        print; print "\tif (error)"; print "\t\tgoto out_path;"; got_call = 1; next
      }
      in_fn && got_call && !got_label && /^\tpath_put\(&path\);$/ {
        print "out_path:"; got_label = 1
      }
      in_fn && /^}$/                            { in_fn = 0 }
      { print }
      END { if (!(got_call && got_label)) exit 3 }
    ' "$F" > "$F.statx" || { rm -f "$F.statx"; echo "::warning::statx-fix: vfs_statx() layout not recognised after SUSFS, 5.10.276 error check not restored (upstream calls the old behaviour harmless)"; exit 0; }
    mv "$F.statx" "$F"
    [[ $(grep -c 'goto out_path;' "$F") -eq 1 && $(grep -c '^out_path:$' "$F") -eq 1 ]] \
      || { echo "::error::statx-fix: unexpected result in $F"; exit 1; }
    echo "==> SUSFS: restored the 5.10.276 vfs_statx error check on top of SUSFS"
    ;;
  *) echo "usage: $0 lift|restore" >&2; exit 2 ;;
esac
