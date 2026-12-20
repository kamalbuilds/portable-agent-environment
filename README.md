<p align="center">
  <img src="assets/icon.png" width="128" height="128" alt="Portable Agent Environment icon: a smiling suitcase robot with a terminal prompt">
</p>

<h1 align="center">Portable Agent Environment</h1>

<p align="center"><strong>One command takes a fresh macOS or Linux VM to a working agent machine.</strong></p>

<p align="center">
  <img alt="platforms" src="https://img.shields.io/badge/platforms-macOS%20%7C%20Linux-111827">
  <img alt="license" src="https://img.shields.io/badge/license-MIT-22c55e">
  <img alt="mcp" src="https://img.shields.io/badge/MCP-6%20clients-7c3aed">
  <img alt="agent plugins" src="https://img.shields.io/badge/Agent%20Plugins-1.0-f97316">
  <img alt="skillwatch" src="https://img.shields.io/badge/skillwatch-Go%20binary-0ea5e9">
</p>

Portable Agent Environment ports the agent stack you already use on your laptop: skills, rules, MCP servers, custom CLI tools, agent instructions, runtimes and verification. Move it from a local machine to a fresh VM, or from one VM to another, without rebuilding your setup by hand.

```sh
git clone https://github.com/kamalbuilds/portable-agent-environment.git
cd portable-agent-environment
cp .env.example .env
./bootstrap.sh --profile core
./bootstrap.sh --verify
```

## Works with

<table>
  <tr>
    <td align="center"><img src="assets/agents/tile-claude.png" width="56" alt="Claude"><br><sub>Claude Code</sub></td>
    <td align="center"><img src="assets/agents/tile-cursor.png" width="56" alt="Cursor"><br><sub>Cursor</sub></td>
    <td align="center"><img src="assets/agents/tile-antigravity.png" width="56" alt="Anti-Gravity"><br><sub>Anti-Gravity</sub></td>
    <td align="center"><img src="assets/agents/tile-codex.png" width="56" alt="Codex"><br><sub>Codex</sub></td>
    <td align="center"><img src="assets/agents/tile-opencode.png" width="56" alt="OpenCode"><br><sub>OpenCode</sub></td>
    <td align="center"><img src="assets/agents/tile-grok.png" width="56" alt="Grok Build"><br><sub>Grok Build</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="assets/agents/tile-devin.png" width="56" alt="Devin"><br><sub>Devin</sub></td>
    <td align="center"><img src="assets/agents/tile-gemini.png" width="56" alt="Gemini"><br><sub>Gemini</sub></td>
    <td align="center"><img src="assets/agents/tile-tailscale.png" width="56" alt="Tailscale"><br><sub>Tailscale</sub></td>
    <td align="center"><img src="assets/agents/tile-docker.png" width="56" alt="Docker"><br><sub>Docker</sub></td>
    <td align="center"><img src="assets/agents/tile-github.png" width="56" alt="GitHub"><br><sub>GitHub</sub></td>
  </tr>
</table>

## Port from anywhere to anywhere

```sh
# Local machine -> fresh VM (copies repo and agent-config, never secrets)
./port/transfer.sh user@vm-host --profile core

# Copy memory and project state as well
./persistence/sync.sh backup
./port/transfer.sh user@vm-host --with-state

# VM -> VM: run the same command from the source VM
./port/transfer.sh user@other-vm --profile full
```

`port/transfer.sh` uses rsync over SSH, runs `bootstrap.sh` on the target, and restores the state archive when requested. Put `.env` on the target separately, or pass `GITHUB_PERSONAL_ACCESS_TOKEN` through the target environment. Secrets never travel in the transfer.

## What gets ported

| Layer | Source | Result |
|---|---|---|
| System packages | Homebrew or apt | `git`, `curl`, `jq`, `rg`, `python3`, `unzip`, `rsync`, `gh` |
| Runtimes | Pinned tarball / installer | Node, npm, uv, Python tooling |
| Agent CLIs | npm and platform casks | Claude Code, Codex; full profile adds OpenCode, Devin, Grok, OCU |
| Skills and rules | `kamalbuilds/agent-config` | 700+ shared skills, Claude skills, rules, agents, hooks, commands |
| Custom tools | `agent-config/bin` | `peer`, `freecode`, `mcpx`, `skill`, `research-lane`, `tier-route`, `xsignals`, `gtm` and more |
| MCP servers | `mcp/servers.json` | Rendered into Cursor, Claude, Codex, Grok, Devin and mcpx |
| Evolution watcher | `skills-watch` Go binary | `skillwatch` live skill timeline and local snapshot diffs |
| Persistence | `persistence/sync.sh` | Memory directories archived and restored without credentials |

## Dynamic skills: `skillwatch`

Skills are not static. `skillwatch` is a local Go binary that scans your skill store, reads git history, and shows how the skill library is evolving right now. It also records local snapshots so you can see changes made since the last run.

<p align="center"><img src="assets/skillwatch-card.png" alt="skillwatch terminal output" width="720"></p>

```sh
skillwatch --repo ~/agent-config
skillwatch --repo ~/agent-config --watch --interval 2s
skillwatch --repo ~/agent-config --json --days 60 --limit 20
```

Real output from `~/agent-config`:

```text
skillwatch  2026-12-20 19:40:21
repo: /Users/kamal/agent-config
skills: 700 shared + 171 claude = 871
evolution (60d): +302 added  ~27 updated  -17 removed
activity: ·▁▁·▁▁·····▁▁···▁··█··▁···▁▁
recent changes:
  2026-12-20 ~ claude    identity-profiles (d066d67)
  2026-12-19 - shared    macos-use (de71a6f)
  2026-12-15 ~ shared    peer-team (95569f7)
  2026-12-15 + shared    quarantine (44a1ffa)
```

- `--watch` refreshes in place and highlights live changes.
- `--json` returns counts, per-day activity, events and local diffs for scripts.
- Snapshots live in `~/.portable-agent-state/skillwatch/` and are compared on every run.
- Build from source with `cd skills-watch && make build`; prebuilt binaries for macOS arm64, Linux arm64 and Linux amd64 live in `bin/`.

## Layers

| Path | Purpose |
|---|---|
| `bootstrap.sh` | One command: system, tools, agent-config, MCP, verification |
| `system/install.sh` | Homebrew or apt base packages |
| `binaries/install-tools.sh` | Node, uv, Claude Code, Codex, `skillwatch`, optional full profile |
| `mcp/servers.json` + `mcp/render.py` | Portable MCP definitions rendered into every client |
| `port/transfer.sh` | Local to VM and VM to VM transfer over SSH |
| `persistence/sync.sh` | Memory backup, list and restore |
| `verification/` | Tools, MCP and agent checks with red/green coverage |
| `skills-watch/` | Go source and tests for `skillwatch` |
| `golden/snapshot.sh` | Clone a validated Lima VM into a reusable golden instance |
| `plugins/` | Agent Plugins metadata and skill |
| `assets/` | Cute project icon and real agent logos |

## Configuration

Copy `.env.example` to `.env` and fill in tokens. `.env` is gitignored and copied to `~/agent-config/.env` with mode 600. With no `.env`, pass `--no-secrets` to render empty placeholders. The private `agent-config` repo clones with an authenticated `gh` session or `GITHUB_PERSONAL_ACCESS_TOKEN`; pass `--agent-config-src DIR` to copy a local checkout.

```sh
./bootstrap.sh --profile full --with-tailscale
./bootstrap.sh --agent-config-src /path/to/agent-config --no-secrets
./bootstrap.sh --dry-run
./bootstrap.sh --verify
```

## Verification

`./bootstrap.sh --verify` runs three checks and exits non-zero on any failure:

- `verification/check-tools.sh`: required CLI binaries, including `skillwatch`
- `verification/check-mcp.py`: every client config parses and carries the required MCP servers
- `verification/check-agents.sh`: config links exist, skills resolve, custom tools are linked

### Clean VM validation

Validated on a fresh Debian 13 Lima VM and on the Grok Bot macOS 26.6.2 Apple Virtual Machine with `./bootstrap.sh --no-secrets --profile core`:

- Tools: `git`, `curl`, `jq`, `rg`, `python3`, `uv`, `node`, `npm`, `claude`, `codex`, `skillwatch`
- MCP: 7 servers rendered into 6 client configs (Cursor, Claude, mcpx, Devin, Codex, Grok)
- Agents: 630 Claude skill links, 700 shared skill directories on macOS; 643 links and 702 directories on Debian; custom tools `peer`, `freecode`, `mcpx`, `skillwatch` linked
- Red/green checks: removing `codex` fails `check-tools`, removing `exa` fails `check-mcp`, removing `peer` fails `check-agents`; restoring each returns `verify: all checks passed`

## Golden image

After verification, clone the clean VM as a reusable base instance and keep only configuration, secrets and persistent memory outside it:

```sh
./golden/snapshot.sh portable-agent-test portable-agent-golden-2026-12-20
limactl start portable-agent-golden-2026-12-20
```

## Persistence

```sh
./persistence/sync.sh backup
./persistence/sync.sh list
./persistence/sync.sh restore
```

Archives live in `~/.portable-agent-state/portable-agent-state.tar.gz` and cover agent memory directories only. Credentials stay in `.env` and are never archived.

## Adding a client

Add the server to `mcp/servers.json`, add its client target in `mcp/render.py`, then run `./mcp/install.sh` and `./bootstrap.sh --verify`.

## Icon

The suitcase robot is the project icon. It carries your agent stack in one case: `assets/icon.svg`, `assets/icon.png`, `assets/icon-1024.png`.
