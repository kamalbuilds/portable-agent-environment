#!/usr/bin/env python3
"""Render portable MCP server definitions into every supported agent client."""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
import tempfile
from pathlib import Path

PLACEHOLDER = re.compile(r"\$\{([A-Za-z_][A-Za-z0-9_]*)\}")


def expand(value, env):
    if isinstance(value, str):
        def repl(match):
            name = match.group(1)
            if name == "HOME":
                return str(Path.home())
            return str(env.get(name, ""))
        return PLACEHOLDER.sub(repl, value)
    if isinstance(value, list):
        return [expand(v, env) for v in value]
    if isinstance(value, dict):
        return {k: expand(v, env) for k, v in value.items()}
    return value


def load_servers(path):
    with open(path, "r", encoding="utf-8") as f:
        raw = json.load(f)
    env = dict(os.environ)
    out = {}
    for name, cfg in raw.items():
        if not isinstance(cfg, dict):
            continue
        transport = cfg.get("transport") or ("http" if cfg.get("url") else "stdio")
        item = {"transport": transport, "required": bool(cfg.get("required", False))}
        if transport == "http":
            item["url"] = expand(cfg.get("url", ""), env)
        else:
            item["command"] = expand(cfg.get("command", ""), env)
            item["args"] = expand(cfg.get("args", []), env)
            item["env"] = expand(cfg.get("env", {}), env)
        out[name] = item
    return out


def atomic_write(path, text, mode=0o644):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix=".portable-", dir=str(path.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(text)
        os.chmod(tmp, mode)
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)


def client_entry(cfg, flavor):
    if cfg["transport"] == "http":
        if flavor == "mcpx":
            return {"type": "http", "url": cfg["url"]}
        if flavor == "devin":
            return {"url": cfg["url"], "transport": "http"}
        return {"url": cfg["url"]}
    if flavor == "mcpx":
        out = {"type": "stdio", "command": cfg["command"], "args": cfg["args"]}
        if cfg.get("env"):
            out["env"] = {k: v for k, v in cfg["env"].items() if v}
        return out
    out = {"command": cfg["command"], "args": cfg["args"]}
    if cfg.get("env"):
        out["env"] = {k: v for k, v in cfg["env"].items() if v}
    return out


def render_json_client(path, servers, flavor, preserve=False):
    path = Path(path)
    data = {}
    if preserve and path.exists():
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
            if not isinstance(data, dict):
                data = {}
        except (ValueError, OSError):
            data = {}
    rendered = {name: client_entry(cfg, flavor) for name, cfg in servers.items()}
    if flavor == "mcpx":
        data = rendered
    else:
        data["mcpServers"] = rendered
    atomic_write(path, json.dumps(data, indent=2, sort_keys=True) + "\n", 0o600)


def toml_value(value):
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, (int, float)):
        return str(value)
    return json.dumps(str(value))


def toml_servers_block(name, cfg, flavor):
    lines = [f'[mcp_servers."{name}"]']
    if cfg["transport"] == "http":
        lines.append(f'url = {toml_value(cfg["url"])}')
    else:
        lines.append(f'command = {toml_value(cfg["command"])}')
        args = ", ".join(toml_value(a) for a in cfg.get("args", []))
        lines.append(f"args = [{args}]")
        if cfg.get("env"):
            lines.append("")
            lines.append(f'[mcp_servers."{name}".env]')
            for key, value in sorted(cfg["env"].items()):
                if value:
                    lines.append(f'{key} = {toml_value(value)}')
    if flavor == "grok":
        lines.append("enabled = true")
    return "\n".join(lines) + "\n"


def merge_toml(path, servers, flavor):
    path = Path(path)
    text = path.read_text(encoding="utf-8") if path.exists() else ""
    lines = text.splitlines()
    out = []
    skip = False
    for line in lines:
        stripped = line.strip()
        if stripped.startswith("[mcp_servers."):
            m = re.match(r'^\[mcp_servers\.(?:"([^"]+)"|([^\].]+))(?:\.[^\]]+)?\]', stripped)
            if m:
                key = m.group(1) or m.group(2)
                skip = key in servers
                if skip:
                    continue
        elif stripped.startswith("[") and not stripped.startswith("[mcp_servers."):
            skip = False
        if not skip:
            out.append(line)
    while out and out[-1].strip() == "":
        out.pop()
    out.append("")
    for name, cfg in servers.items():
        out.append(toml_servers_block(name, cfg, flavor))
    atomic_write(path, "\n".join(out).rstrip() + "\n", 0o600)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--servers", default=os.path.join(os.path.dirname(__file__), "servers.json"))
    ap.add_argument("--home", default=str(Path.home()))
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()
    servers = load_servers(args.servers)
    home = Path(args.home)
    targets = {
        "cursor": home / ".cursor" / "mcp.json",
        "claude": home / ".claude" / "settings.json",
        "mcpx": home / ".config" / "mcpx" / "servers.json",
        "devin": home / ".config" / "devin" / "config.json",
        "codex": home / ".codex" / "config.toml",
        "grok": home / ".grok" / "config.toml",
    }
    if args.check:
        missing = []
        for name, path in targets.items():
            if not path.exists():
                missing.append(str(path))
        if missing:
            print("missing MCP config: " + ", ".join(missing))
            return 1
        print(f"mcp configs present: {len(targets)} files, {len(servers)} servers")
        return 0
    render_json_client(targets["cursor"], servers, "cursor", preserve=False)
    render_json_client(targets["claude"], servers, "claude", preserve=True)
    if not targets["mcpx"].is_symlink():
        render_json_client(targets["mcpx"], servers, "mcpx", preserve=False)
    render_json_client(targets["devin"], servers, "devin", preserve=True)
    merge_toml(targets["codex"], servers, "codex")
    merge_toml(targets["grok"], servers, "grok")
    print(f"rendered {len(servers)} MCP servers into {len(targets)} clients")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
