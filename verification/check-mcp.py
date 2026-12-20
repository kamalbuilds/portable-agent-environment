#!/usr/bin/env python3
"""Verify every agent client carries the portable MCP server definitions."""

from __future__ import annotations

import json
import sys
from pathlib import Path

try:
    import tomllib
except ImportError:  # Python 3.10
    tomllib = None

ROOT = Path(__file__).resolve().parent.parent
SERVERS = json.loads((ROOT / "mcp" / "servers.json").read_text(encoding="utf-8"))
HOME = Path.home()
JSON_TARGETS = [
    HOME / ".cursor" / "mcp.json",
    HOME / ".claude" / "settings.json",
    HOME / ".config" / "mcpx" / "servers.json",
    HOME / ".config" / "devin" / "config.json",
]
TOML_TARGETS = [HOME / ".codex" / "config.toml", HOME / ".grok" / "config.toml"]


def json_servers(path):
    data = json.loads(path.read_text(encoding="utf-8"))
    if path.parent.name == "mcpx":
        return set(data.keys()) if isinstance(data, dict) else set()
    return set((data.get("mcpServers") or {}).keys())


def toml_servers(path):
    text = path.read_text(encoding="utf-8")
    if tomllib is not None:
        data = tomllib.loads(text)
        return set((data.get("mcp_servers") or {}).keys())
    names = set()
    for line in text.splitlines():
        s = line.strip()
        if s.startswith("[mcp_servers."):
            rest = s[len("[mcp_servers."):]
            if rest.startswith('"'):
                names.add(rest.split('"')[1])
            else:
                names.add(rest.split("]")[0].split(".")[0])
    return names


def main():
    failed = 0
    for path in JSON_TARGETS:
        if not path.exists():
            print(f"  FAIL missing {path}")
            failed += 1
            continue
        try:
            names = json_servers(path)
        except ValueError as exc:
            print(f"  FAIL invalid JSON {path}: {exc}")
            failed += 1
            continue
        missing = [n for n, c in SERVERS.items() if c.get("required") and n not in names]
        if missing:
            print(f"  FAIL {path} missing required {missing}")
            failed += 1
        else:
            print(f"  ok   {path} ({len(names)} servers)")
    for path in TOML_TARGETS:
        if not path.exists():
            print(f"  FAIL missing {path}")
            failed += 1
            continue
        try:
            names = toml_servers(path)
        except Exception as exc:  # noqa: BLE001
            print(f"  FAIL invalid TOML {path}: {exc}")
            failed += 1
            continue
        missing = [n for n, c in SERVERS.items() if c.get("required") and n not in names]
        if missing:
            print(f"  FAIL {path} missing required {missing}")
            failed += 1
        else:
            print(f"  ok   {path} ({len(names)} servers)")
    if failed:
        print(f"check-mcp: {failed} failures")
        return 1
    print("check-mcp: ok")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
