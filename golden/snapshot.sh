#!/usr/bin/env bash
# Clone a validated, stopped Lima VM into a reusable golden instance.
set -euo pipefail
INSTANCE="${1:-portable-agent-test}"
GOLDEN="${2:-portable-agent-golden-$(date +%Y%m%d)}"
if ! command -v limactl >/dev/null 2>&1; then
  echo "golden/snapshot.sh: limactl not found" >&2
  exit 1
fi
if limactl list --json 2>/dev/null | grep -q "\"name\":\"$INSTANCE\""; then
  :
fi
STATE="$(limactl list "$INSTANCE" --json 2>/dev/null | python3 -c 'import json,sys; print(json.load(sys.stdin).get("status",""))' 2>/dev/null || true)"
if [ "$STATE" = "Running" ]; then
  echo "golden: stopping $INSTANCE before clone"
  limactl stop "$INSTANCE"
fi
if limactl list "$GOLDEN" --json >/dev/null 2>&1; then
  echo "golden: instance $GOLDEN already exists; choose another name" >&2
  exit 1
fi
limactl clone "$INSTANCE" "$GOLDEN"
echo "golden instance ready: $GOLDEN (start with: limactl start $GOLDEN)"
