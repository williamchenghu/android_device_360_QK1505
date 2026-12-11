#!/usr/bin/env bash
# QK1505 bootstrap: reconstruct the kernel tree after repo sync.
#
# Wraps kernel/360/QK1505/apply.sh (patch-stack form). Run from anywhere
# inside the LineageOS tree (the tree root is derived from this script's
# location: <tree>/device/360/QK1505/scripts/bootstrap.sh). Idempotent.
set -euo pipefail

device_dir=$(cd "$(dirname "$0")/.." && pwd)
tree_root=$(cd "$device_dir/../../.." && pwd)
kernel_apply="$tree_root/kernel/360/QK1505/apply.sh"

if [ ! -f "$kernel_apply" ]; then
    echo "scripts/bootstrap.sh: $kernel_apply not found" >&2
    echo "did you run repo sync with local_manifests/qk1505.xml in place?" >&2
    exit 1
fi

exec bash "$kernel_apply"
