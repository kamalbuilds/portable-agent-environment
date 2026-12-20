#!/usr/bin/env bash
# Snapshot a validated Lima VM as a reusable golden image.
set -euo pipefail
INSTANCE="${1:-portable-agent-test}"
TAG="${2:-verified-$(date +%Y%m%d)}"
if ! command -v limactl >/dev/null 2>&1; then
  echo "golden/snapshot.sh: limactl not found" >&2
  exit 1
fi
limactl snapshot create "$INSTANCE" --tag "$TAG"
limactl snapshot list "$INSTANCE"
echo "golden snapshot ready: instance=$INSTANCE tag=$TAG"
