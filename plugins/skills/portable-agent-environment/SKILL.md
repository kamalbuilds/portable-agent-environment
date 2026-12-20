---
name: portable-agent-environment
description: Use when provisioning or verifying a fresh macOS or Linux VM for agent work.
---

# Portable Agent Environment

Use `bootstrap.sh` in this repository to provision a fresh machine with the pinned runtimes, agent CLIs, skills, rules, MCP servers and custom tools.

- `./bootstrap.sh --profile core` installs base runtimes, clones `agent-config`, renders MCP configs and links custom tools.
- `./bootstrap.sh --profile full` also installs optional agent CLIs available for the platform.
- `./bootstrap.sh --verify` runs `verification/run-all.sh` without changing the machine.
- `./persistence/sync.sh backup` and `restore` move agent memory and project state without credentials.
