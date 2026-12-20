#!/usr/bin/env bash
# Move portable agent state between machines. Credentials are never included.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/manifest/versions.env"
STATE_DIR="$PORTABLE_STATE_DIR"
ARCHIVE="$STATE_DIR/portable-agent-state.tar.gz"
PATHS=(
  "$HOME/.local/share/ai-memory"
  "$HOME/.claude/memory"
  "$HOME/.grok/memory"
  "$HOME/.codex/memories"
)

usage() {
  echo "usage: $0 backup|restore|list" >&2
  exit 2
}
cmd="${1:-}"
case "$cmd" in
  backup)
    mkdir -p "$STATE_DIR"
    existing=()
    for p in "${PATHS[@]}"; do [ -e "$p" ] && existing+=("${p#$HOME/}"); done
    if [ "${#existing[@]}" -eq 0 ]; then
      echo "persistence: no state paths present to archive" >&2
      exit 1
    fi
    tar -czf "$ARCHIVE" -C "$HOME" "${existing[@]}"
    chmod 600 "$ARCHIVE"
    echo "persistence: wrote $ARCHIVE (${#existing[@]} paths)"
    ;;
  restore)
    [ -f "$ARCHIVE" ] || { echo "persistence: missing $ARCHIVE" >&2; exit 1; }
    tar -xzf "$ARCHIVE" -C "$HOME"
    echo "persistence: restored $ARCHIVE"
    ;;
  list)
    if [ -f "$ARCHIVE" ]; then
      tar -tzf "$ARCHIVE"
    else
      echo "persistence: no archive at $ARCHIVE"
    fi
    ;;
  *) usage ;;
esac
