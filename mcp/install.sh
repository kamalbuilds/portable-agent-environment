#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
python3 "$ROOT/mcp/render.py" --servers "$ROOT/mcp/servers.json" --home "$HOME"
