#!/usr/bin/env bash
set -euo pipefail
HOME="${HOME:-$HOME}"
FAILED=0
ok(){ printf '  ok   %s\n' "$1"; }
bad(){ printf '  FAIL %s\n' "$1"; FAILED=$((FAILED + 1)); }

check_path() {
  local p="$1" label="$2"
  if [ -e "$p" ] || [ -L "$p" ]; then ok "$label -> $p"; else bad "missing $label ($p)"; fi
}

for p in \
  "$HOME/agent-config" \
  "$HOME/.claude/CLAUDE.md" \
  "$HOME/.claude/agents" \
  "$HOME/.claude/commands" \
  "$HOME/.claude/hooks" \
  "$HOME/.claude/skills" \
  "$HOME/.claude/settings.json" \
  "$HOME/.agents/skills" \
  "$HOME/.config/agent-rules" \
  "$HOME/.codex/AGENTS.md" \
  "$HOME/.config/opencode/opencode.json" \
  "$HOME/.grok/AGENTS.md" \
  "$HOME/.gemini/GEMINI.md" \
  "$HOME/.local/bin/peer" \
  "$HOME/.local/bin/freecode" \
  "$HOME/.local/bin/mcpx"; do
  check_path "$p" "$(basename "$p")"
done

if [ -d "$HOME/.claude/skills" ]; then
  count=$(find "$HOME/.claude/skills" -maxdepth 1 -type l 2>/dev/null | wc -l | tr -d ' ')
  if [ "$count" -ge 100 ]; then ok "claude skill links: $count"; else bad "claude skill links too few: $count"; fi
  broken=$(find "$HOME/.claude/skills" -maxdepth 1 -type l ! -exec test -e {} \; -print 2>/dev/null | wc -l | tr -d ' ')
  if [ "$broken" -eq 0 ]; then ok "claude skill links resolve"; else bad "broken claude skill links: $broken"; fi
fi
if [ -d "$HOME/.agents/skills" ]; then
  count=$(find -L "$HOME/.agents/skills" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l | tr -d ' ')
  if [ "$count" -ge 100 ]; then ok "shared skill dirs: $count"; else bad "shared skill dirs too few: $count"; fi
fi
if [ "$FAILED" -gt 0 ]; then
  echo "check-agents: $FAILED failures"
  exit 1
fi
echo "check-agents: ok"
