#!/usr/bin/env bash
# Install pinned runtimes and agent CLIs into $HOME/.local.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/manifest/versions.env"
export PATH="$HOME/.local/bin:$HOME/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"

PROFILE="core"
WITH_TAILSCALE=0
while [ $# -gt 0 ]; do
  case "$1" in
    --profile) PROFILE="${2:-core}"; shift 2 ;;
    --with-tailscale) WITH_TAILSCALE=1; shift ;;
    *) echo "install-tools: unknown arg $1" >&2; exit 2 ;;
  esac
done

mkdir -p "$HOME/.local/bin" "$HOME/.local/share/portable-agent"

node_platform() {
  case "$(uname -s)" in
    Darwin) echo "darwin" ;;
    Linux) echo "linux" ;;
    *) echo "unsupported" ;;
  esac
}

node_arch() {
  case "$(uname -m)" in
    arm64|aarch64) echo "arm64" ;;
    x86_64|amd64) echo "x64" ;;
    *) echo "unsupported" ;;
  esac
}

install_node() {
  if command -v node >/dev/null 2>&1 && command -v npm >/dev/null 2>&1; then
    echo "  ok   node $(node --version)"
    return 0
  fi
  local plat arch dir url
  plat="$(node_platform)"; arch="$(node_arch)"
  dir="$HOME/.local/share/portable-agent/node-v${NODE_VERSION}-${plat}-${arch}"
  url="https://nodejs.org/dist/v${NODE_VERSION}/node-v${NODE_VERSION}-${plat}-${arch}.tar.xz"
  if [ ! -x "$dir/bin/node" ]; then
    echo "  fetch $url"
    mkdir -p "$dir"
    if ! curl -fsSL "$url" | tar -xJ --strip-components=1 -C "$dir"; then
      echo "  FAIL node tarball download failed: $url" >&2
      return 1
    fi
  fi
  ln -sfn "$dir/bin/node" "$HOME/.local/bin/node"
  ln -sfn "$dir/bin/npm" "$HOME/.local/bin/npm"
  ln -sfn "$dir/bin/npx" "$HOME/.local/bin/npx"
  echo "  ok   node $(node --version)"
}

install_uv() {
  if command -v uv >/dev/null 2>&1; then
    echo "  ok   uv $(uv --version)"
    return 0
  fi
  echo "  install uv"
  curl -LsSf https://astral.sh/uv/install.sh | sh
  export PATH="$HOME/.local/bin:$PATH"
  command -v uv >/dev/null 2>&1 || { echo "  FAIL uv install" >&2; return 1; }
  echo "  ok   uv $(uv --version)"
}

install_npm_cli() {
  local bin="$1" pkg="$2" ver="$3"
  if command -v "$bin" >/dev/null 2>&1; then
    echo "  ok   $bin $(command -v "$bin")"
    return 0
  fi
  echo "  npm install -g --prefix $HOME/.local $pkg@$ver"
  npm install -g --prefix "$HOME/.local" "$pkg@$ver"
  if [ ! -e "$HOME/.local/bin/$bin" ]; then
    echo "  FAIL $bin not linked after npm install" >&2
    return 1
  fi
  echo "  ok   $bin $(command -v "$bin")"
}

install_opencode() {
  if command -v opencode >/dev/null 2>&1; then
    echo "  ok   opencode $(command -v opencode)"
    return 0
  fi
  echo "  install opencode"
  if curl -fsSL https://opencode.ai/install | bash; then
    if [ -x "$HOME/.opencode/bin/opencode" ]; then
      ln -sfn "$HOME/.opencode/bin/opencode" "$HOME/.local/bin/opencode"
    fi
    echo "  ok   opencode $(command -v opencode || echo missing)"
  else
    echo "  WARN opencode installer failed" >&2
  fi
}

install_macos_cask() {
  local bin="$1" cask="$2"
  if command -v "$bin" >/dev/null 2>&1; then
    echo "  ok   $bin $(command -v "$bin")"
    return 0
  fi
  if [ "$(uname -s)" != "Darwin" ] || ! command -v brew >/dev/null 2>&1; then
    echo "  WARN $bin unavailable on this platform" >&2
    return 0
  fi
  echo "  brew install --cask $cask"
  brew install --cask "$cask" || echo "  WARN brew cask $cask failed" >&2
}

install_skillwatch() {
  local os arch src
  case "$(uname -s)" in Darwin) os=darwin ;; Linux) os=linux ;; *) os=unsupported ;; esac
  case "$(uname -m)" in arm64|aarch64) arch=arm64 ;; x86_64|amd64) arch=amd64 ;; *) arch=unsupported ;; esac
  src="$ROOT/bin/skillwatch-${os}-${arch}"
  if [ -x "$src" ]; then
    ln -sfn "$src" "$HOME/.local/bin/skillwatch"
    echo "  ok   skillwatch -> $src"
  elif command -v go >/dev/null 2>&1 && [ -d "$ROOT/skills-watch" ]; then
    (cd "$ROOT/skills-watch" && go build -o "$HOME/.local/bin/skillwatch" .)
    echo "  ok   skillwatch built with go"
  else
    echo "  WARN skillwatch binary unavailable for ${os}-${arch}" >&2
  fi
}

echo "tools: profile=$PROFILE"
install_node
install_uv
install_skillwatch
install_npm_cli claude "@anthropic-ai/claude-code" "$CLAUDE_CODE_VERSION"
install_npm_cli codex "@openai/codex" "$CODEX_VERSION"
if [ "$PROFILE" = "full" ]; then
  install_opencode
  install_macos_cask devin devin-cli
  install_macos_cask ocu opencomputeruse
  if [ -n "${GROK_INSTALL_URL:-}" ]; then
    echo "  install grok from GROK_INSTALL_URL"
    curl -fsSL "$GROK_INSTALL_URL" | bash || echo "  WARN grok installer failed" >&2
  elif ! command -v grok >/dev/null 2>&1; then
    echo "  WARN grok binary not installed (set GROK_INSTALL_URL or place grok in PATH)" >&2
  else
    echo "  ok   grok $(command -v grok)"
  fi
fi
if [ "$WITH_TAILSCALE" = "1" ]; then
  if ! command -v tailscale >/dev/null 2>&1 && [ ! -x /Applications/Tailscale.app/Contents/MacOS/Tailscale ]; then
    if [ "$(uname -s)" = "Darwin" ] && command -v brew >/dev/null 2>&1; then
      brew install --cask tailscale || echo "  WARN tailscale cask failed" >&2
    elif command -v curl >/dev/null 2>&1; then
      curl -fsSL https://tailscale.com/install.sh | sh || echo "  WARN tailscale install failed" >&2
    fi
  else
    echo "  ok   tailscale present"
  fi
fi
