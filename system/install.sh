#!/usr/bin/env bash
# Install base system packages on macOS or Debian/Ubuntu Linux.
set -euo pipefail

export PATH="$HOME/.local/bin:$HOME/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"

SUDO=""
if [ "$(id -u)" -ne 0 ]; then
  if command -v sudo >/dev/null 2>&1; then SUDO="sudo"; else
    echo "system/install.sh: need root or sudo to install packages" >&2
    exit 1
  fi
fi

OS="$(uname -s)"
echo "system: OS=$OS arch=$(uname -m)"

if [ "$OS" = "Darwin" ]; then
  if ! command -v brew >/dev/null 2>&1; then
    echo "system: installing Homebrew"
    NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    if [ -x /opt/homebrew/bin/brew ]; then eval "$(/opt/homebrew/bin/brew shellenv)"; fi
    if [ -x /usr/local/bin/brew ]; then eval "$(/usr/local/bin/brew shellenv)"; fi
  fi
  for pkg in git curl jq ripgrep python@3.12 unzip; do
    if brew list --formula "$pkg" >/dev/null 2>&1; then
      echo "  ok   brew $pkg"
    else
      echo "  brew install $pkg"
      brew install "$pkg"
    fi
  done
  if ! command -v gh >/dev/null 2>&1; then
    brew install gh || echo "system: gh install skipped" >&2
  fi
elif [ "$OS" = "Linux" ] && command -v apt-get >/dev/null 2>&1; then
  $SUDO env DEBIAN_FRONTEND=noninteractive apt-get update -y
  $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y \
    git curl jq ripgrep python3 python3-venv python3-pip build-essential \
    unzip ca-certificates openssh-client rsync xz-utils
  if ! command -v gh >/dev/null 2>&1; then
    $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y gh || echo "system: gh not available from apt" >&2
  fi
else
  echo "system: unsupported OS $OS (supported: macOS, Debian/Ubuntu)" >&2
  exit 1
fi

for tool in git curl jq rg python3; do
  if command -v "$tool" >/dev/null 2>&1; then
    echo "  ok   $tool: $(command -v "$tool")"
  else
    echo "  FAIL $tool missing" >&2
    exit 1
  fi
done
