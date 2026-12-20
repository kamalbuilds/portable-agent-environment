#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export PATH="$HOME/.local/bin:$HOME/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
PROFILE="core"
while [ $# -gt 0 ]; do
  case "$1" in --profile) PROFILE="${2:-core}"; shift 2 ;; *) shift ;; esac
done

REQUIRED=(git curl jq rg python3 uv node npm claude codex skillwatch)
if [ "$PROFILE" = "full" ]; then
  REQUIRED+=(gh opencode)
fi
FAILED=0
for tool in "${REQUIRED[@]}"; do
  if command -v "$tool" >/dev/null 2>&1; then
    printf '  ok   %-10s %s\n' "$tool" "$(command -v "$tool")"
  else
    printf '  FAIL %-10s missing\n' "$tool"
    FAILED=$((FAILED + 1))
  fi
done
if [ "$FAILED" -gt 0 ]; then
  echo "check-tools: $FAILED missing"
  exit 1
fi
echo "check-tools: ok"
