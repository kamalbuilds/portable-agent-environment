#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROFILE="core"
while [ $# -gt 0 ]; do
  case "$1" in --profile) PROFILE="${2:-core}"; shift 2 ;; *) shift ;; esac
done
FAILED=0
run_check() {
  local label="$1"; shift
  echo "== $label =="
  if "$@"; then :; else FAILED=$((FAILED + 1)); fi
}
run_check "tools" bash "$ROOT/verification/check-tools.sh" --profile "$PROFILE"
run_check "mcp" python3 "$ROOT/verification/check-mcp.py"
run_check "agents" bash "$ROOT/verification/check-agents.sh"
if [ "$FAILED" -gt 0 ]; then
  echo "verify: $FAILED check groups failed"
  exit 1
fi
echo "verify: all checks passed"
