#!/usr/bin/env bash
# Bring a fresh macOS or Debian/Ubuntu machine to a working agent environment.
#
#   ./bootstrap.sh                         install runtimes, agent-config, MCP, verify
#   ./bootstrap.sh --profile full          also install optional agent CLIs
#   ./bootstrap.sh --with-tailscale        install Tailscale when missing
#   ./bootstrap.sh --no-secrets            render empty secret placeholders
#   ./bootstrap.sh --agent-config-src DIR  copy agent-config from a local directory
#   ./bootstrap.sh --dry-run               print planned actions
#   ./bootstrap.sh --verify                run verification only
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$ROOT/manifest/versions.env"
export PATH="$HOME/.local/bin:$HOME/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"

PROFILE="core"
VERIFY=0
DRY=0
WITH_TAILSCALE=0
NO_SECRETS=0
AGENT_CONFIG_SRC="${AGENT_CONFIG_SRC:-}"
while [ $# -gt 0 ]; do
  case "$1" in
    --profile) PROFILE="${2:-core}"; shift 2 ;;
    --verify) VERIFY=1; shift ;;
    --dry-run) DRY=1; shift ;;
    --with-tailscale) WITH_TAILSCALE=1; shift ;;
    --no-secrets) NO_SECRETS=1; shift ;;
    --agent-config-src) AGENT_CONFIG_SRC="${2:-}"; shift 2 ;;
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
    *) echo "bootstrap: unknown arg $1" >&2; exit 2 ;;
  esac
done

if [ "$VERIFY" = 1 ]; then
  exec bash "$ROOT/verification/run-all.sh" --profile "$PROFILE"
fi

if [ -f "$ROOT/.env" ]; then
  set -a
  # shellcheck disable=SC1091
  . "$ROOT/.env"
  set +a
fi

if [ "$DRY" = 1 ]; then
  echo "would run system/install.sh"
  echo "would run binaries/install-tools.sh --profile $PROFILE"
  echo "would ensure agent-config at $AGENT_CONFIG_DIR"
  echo "would run agent-config/bootstrap.sh"
  echo "would render MCP configs with mcp/install.sh"
  echo "would run verification/run-all.sh --profile $PROFILE"
  exit 0
fi

echo "== [1/5] system packages =="
bash "$ROOT/system/install.sh"

echo "== [2/5] runtimes and agent CLIs =="
bash "$ROOT/binaries/install-tools.sh" --profile "$PROFILE" $([ "$WITH_TAILSCALE" = 1 ] && echo --with-tailscale)

echo "== [3/5] agent-config =="
ensure_agent_config() {
  if [ -d "$AGENT_CONFIG_DIR/.git" ] || [ -d "$AGENT_CONFIG_DIR/agent-rules" ]; then
    echo "  ok   agent-config present at $AGENT_CONFIG_DIR"
    return 0
  fi
  if [ -n "$AGENT_CONFIG_SRC" ] && [ -d "$AGENT_CONFIG_SRC" ]; then
    echo "  copy $AGENT_CONFIG_SRC -> $AGENT_CONFIG_DIR"
    mkdir -p "$AGENT_CONFIG_DIR"
    cp -a "$AGENT_CONFIG_SRC/." "$AGENT_CONFIG_DIR/"
    return 0
  fi
  if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
    echo "  clone via gh: $AGENT_CONFIG_REPO"
    gh repo clone "$(echo "$AGENT_CONFIG_REPO" | sed -E 's#https?://github.com/##; s#\.git$##')" "$AGENT_CONFIG_DIR"
    return 0
  fi
  if [ -n "${GITHUB_PERSONAL_ACCESS_TOKEN:-}" ]; then
    echo "  clone with token from environment"
    local askpass
    askpass="$(mktemp)"
    cat > "$askpass" <<'ASK'
#!/bin/sh
case "$1" in
  *Username*) echo x-access-token ;;
  *Password*) echo "$GITHUB_PERSONAL_ACCESS_TOKEN" ;;
esac
ASK
    chmod 700 "$askpass"
    if GIT_ASKPASS="$askpass" GIT_TERMINAL_PROMPT=0 git clone "$AGENT_CONFIG_REPO" "$AGENT_CONFIG_DIR"; then
      rm -f "$askpass"
      return 0
    fi
    rm -f "$askpass"
    return 1
  fi
  echo "  clone $AGENT_CONFIG_REPO (public)"
  git clone "$AGENT_CONFIG_REPO" "$AGENT_CONFIG_DIR"
}
ensure_agent_config

if [ -f "$ROOT/.env" ]; then
  install -m 600 "$ROOT/.env" "$AGENT_CONFIG_DIR/.env"
  echo "  ok   copied .env into agent-config (mode 600)"
elif [ -f "$AGENT_CONFIG_DIR/.env" ]; then
  set -a
  # shellcheck disable=SC1091
  . "$AGENT_CONFIG_DIR/.env"
  set +a
else
  NO_SECRETS=1
  echo "  note no .env found; rendering with AGENT_NO_SECRETS=1"
fi
(cd "$AGENT_CONFIG_DIR" && AGENT_NO_SECRETS="$NO_SECRETS" ./bootstrap.sh)

echo "== [4/5] MCP configs =="
bash "$ROOT/mcp/install.sh"

echo "== [5/5] verification =="
bash "$ROOT/verification/run-all.sh" --profile "$PROFILE"

echo
echo "portable-agent-environment ready at $HOME"
