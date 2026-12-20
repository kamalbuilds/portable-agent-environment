# Portable Agent Environment

One bootstrap command takes a fresh macOS or Debian/Ubuntu machine to a working agent environment: pinned runtimes, agent CLIs, skills, rules, MCP servers and custom tools.

```sh
git clone https://github.com/kamalbuilds/portable-agent-environment.git
cd portable-agent-environment
cp .env.example .env
./bootstrap.sh --profile core
./bootstrap.sh --verify
```

## Layers

| Layer | What it does |
|---|---|
| `system/install.sh` | Installs base packages with Homebrew or apt |
| `binaries/install-tools.sh` | Installs pinned Node, uv, Claude Code and Codex; optional full profile adds OpenCode, Devin, Grok and OCU |
| `agent-config` | Clones the config monorepo and runs its bootstrap for skills, rules, agents, hooks and custom CLI tools |
| `mcp/` | Renders portable MCP definitions into Cursor, Claude, Codex, Grok, Devin and mcpx |
| `verification/` | Fails on missing tools, missing MCP configs, broken symlinks or empty skill stores |
| `persistence/sync.sh` | Backs up and restores agent memory and project state without credentials |
| `plugins/` | Agent Plugins metadata and a skill for the environment itself |

## Configuration

Copy `.env.example` to `.env` and fill in tokens. `.env` is gitignored and copied to `~/agent-config/.env` with mode 600. With no `.env`, pass `--no-secrets` to render empty placeholders.

Useful flags:

```sh
./bootstrap.sh --profile full --with-tailscale
./bootstrap.sh --agent-config-src /path/to/agent-config --no-secrets
./bootstrap.sh --dry-run
./bootstrap.sh --verify
```

## Verification

`./bootstrap.sh --verify` runs three checks and exits non-zero on any failure:

- `verification/check-tools.sh`: required CLI binaries and versions
- `verification/check-mcp.py`: every client config parses and carries the required MCP servers
- `verification/check-agents.sh`: config links exist, skills resolve, custom tools are linked

## Persistence

```sh
./persistence/sync.sh backup
./persistence/sync.sh list
./persistence/sync.sh restore
```

Archives live in `~/.portable-agent-state/portable-agent-state.tar.gz` and cover agent memory directories only. Credentials stay in `.env` and are never archived.

## Adding a client

Add the server to `mcp/servers.json`, add its client target in `mcp/render.py`, then run `./mcp/install.sh` and `./bootstrap.sh --verify`.
