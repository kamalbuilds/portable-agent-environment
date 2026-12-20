#!/usr/bin/env bash
# Port the portable environment and agent-config to another machine or VM.
#
#   ./port/transfer.sh user@host [--profile core|full] [--with-state] [--dry-run]
#
# Secrets are never copied. Put the target machine's .env in place separately
# or pass GITHUB_PERSONAL_ACCESS_TOKEN through the target environment.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/manifest/versions.env"
TARGET="${1:-}"
shift || true
PROFILE="core"
WITH_STATE=0
DRY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --profile) PROFILE="${2:-core}"; shift 2 ;;
    --with-state) WITH_STATE=1; shift ;;
    --dry-run) DRY=1; shift ;;
    -h|--help) sed -n '2,9p' "$0"; exit 0 ;;
    *) echo "transfer: unknown arg $1" >&2; exit 2 ;;
  esac
done
if [ -z "$TARGET" ]; then
  echo "usage: $0 user@host [--profile core|full] [--with-state] [--dry-run]" >&2
  exit 2
fi
RSYNC=(rsync -az --delete)
[ "$DRY" = 1 ] && RSYNC+=(--dry-run -v)
EXCLUDES=(--exclude .git --exclude .env --exclude .env.* --exclude '*.log' --exclude .DS_Store --exclude __pycache__)

echo "transfer: $ROOT -> $TARGET"
"${RSYNC[@]}" "${EXCLUDES[@]}" "$ROOT/" "$TARGET:~/portable-agent-environment/"
if [ -d "$AGENT_CONFIG_DIR" ]; then
  echo "transfer: agent-config -> $TARGET"
  "${RSYNC[@]}" "${EXCLUDES[@]}" --exclude 'claude/skills/gstack' "$AGENT_CONFIG_DIR/" "$TARGET:~/agent-config/"
fi
if [ "$WITH_STATE" = 1 ]; then
  if [ -f "$PORTABLE_STATE_DIR/portable-agent-state.tar.gz" ]; then
    echo "transfer: state archive -> $TARGET"
    if [ "$DRY" = 1 ]; then echo "would copy state archive"; else
      ssh "$TARGET" 'mkdir -p ~/.portable-agent-state'
      scp "$PORTABLE_STATE_DIR/portable-agent-state.tar.gz" "$TARGET:~/.portable-agent-state/"
    fi
  else
    echo "transfer: no state archive at $PORTABLE_STATE_DIR; run persistence/sync.sh backup first" >&2
  fi
fi
if [ "$DRY" = 1 ]; then
  echo "would run on $TARGET: cd ~/portable-agent-environment && ./bootstrap.sh --no-secrets --profile $PROFILE"
  exit 0
fi
ssh "$TARGET" "cd ~/portable-agent-environment && ./bootstrap.sh --no-secrets --profile $PROFILE"
if [ "$WITH_STATE" = 1 ]; then
  ssh "$TARGET" "cd ~/portable-agent-environment && ./persistence/sync.sh restore"
fi
echo "transfer: done"
