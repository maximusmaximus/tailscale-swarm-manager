# Tailscale Swarm Manager

An OpenClaw skill for automated infrastructure auditing, updating, and monitoring across a Tailscale network.

## What It Does

- 🔍 **Discovers** all machines on your Tailscale network
- 📋 **Inventories** OS, software, API keys, services, and cron jobs
- 🎯 **Tracks** OpenClaw and Hermes Agent installations specifically
- 🔄 **Updates** packages, software, and configs across all machines
- ✅ **Verifies** services restart and cron jobs resume after updates
- 🔁 **Rechecks** offline machines periodically until they come online
- 📊 **Reports** consolidated infrastructure status

## Quick Start

### 1. Deploy SSH Keys

The agent needs SSH access to each machine. From the agent host:

```bash
# Generate a key if you don't have one
ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519 -N "" -C "mcoverseer@tailscale"

# Copy to each machine (replace user/host)
ssh-copy-id -i ~/.ssh/id_ed25519.pub user@100.x.x.x
```

Or enable Tailscale SSH on each machine:
```bash
sudo tailscale up --ssh
```

### 2. Install the Skill

Copy or symlink the `tailscale-swarm-manager/` directory into your OpenClaw skills directory.

### 3. Run a Scan

```bash
# Scan a single machine
./scripts/infrastructure-scan.sh user@100.x.x.x

# Update a machine
./scripts/update-machine.sh user@100.x.x.x

# Verify after updates
./scripts/verify-machine.sh user@100.x.x.x
```

Or let the OpenClaw agent handle it via the skill — just ask it to "run an infrastructure scan" or "update all machines."

## Cron Schedule

| Job | Schedule | Purpose |
|---|---|---|
| Full infrastructure scan | Every 6 hours | Inventory + update all reachable machines |
| Offline machine recheck | Every 30 minutes | Check if offline machines came back online |
| Post-update verification | After every update | Confirm services + crons healthy |

## State File

Infrastructure state is tracked in `memory/infrastructure-state.json`. This file records:

- Machine status (online/offline, SSH access)
- Software versions (OpenClaw, Hermes, Docker, Node, etc.)
- API key presence (names only, never values)
- Cron job inventory
- Pending updates
- Last scan/update timestamps

## Security

- **Never** stores API key values — only whether keys exist and are valid
- **Never** exposes private SSH keys
- `--dry-run` support on update scripts
- All credentials stay in environment variables or local state files
- The GitHub repo contains no secrets

## API Key & Service Tracking

The scan detects environment variables matching common patterns (`*KEY*`, `*TOKEN*`, `*SECRET*`, `*API*`) and records:
- Variable name
- Whether it's set
- Associated service (inferred from naming)
- Validation status (if checkable)

This gives you a map of which machines have access to which services.

## Architecture

```
tailscale-swarm-manager/
├── SKILL.md                          # Skill definition & procedures
├── README.md                         # This file
├── scripts/
│   ├── infrastructure-scan.sh        # Single-machine inventory
│   ├── update-machine.sh             # Apply updates to a machine
│   └── verify-machine.sh            # Post-update verification
└── templates/
    └── infrastructure-state.json     # State file template
```

## License

MIT
