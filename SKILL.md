# Infrastructure Overseer Skill

Periodically audit, update, and maintain all machines on the Tailscale network.

## Overview

This skill enables an OpenClaw agent to:
1. **Discover** all machines on the Tailscale network
2. **Inventory** each machine's OS, software, API keys, services, and cron jobs
3. **Track** OpenClaw and Hermes Agent installations specifically
4. **Update** packages, software, and configs across all machines
5. **Verify** that updated services restart and cron jobs resume
6. **Recheck** offline machines periodically until they come back online
7. **Report** a consolidated infrastructure status

## Network Map

The Tailscale network is the source of truth. Run `tailscale status` to get the current list.

### Machine Categories

| Category | Action | Frequency |
|---|---|---|
| Online, SSH accessible | Full inventory + updates | Every 6h or on-demand |
| Online, SSH blocked | Log blocker, retry with different auth | Every 1h |
| Offline | Poll until online, then full inventory | Every 30min |
| Android/iOS | Skip (no SSH) | N/A |

## Prerequisites

### SSH Access Setup

The agent needs SSH key-based access to each machine. Deploy the agent's public key:

```bash
# On each target machine:
echo "ssh-ed25519 <PUBLIC_KEY> mcoverseer@tailscale" >> ~/.ssh/authorized_keys
```

Or enable Tailscale SSH:
```bash
sudo tailscale up --ssh
```

### Required Tools on Agent Host

- `tailscale` CLI
- `ssh` client
- `git` (for repo management)

## Inventory Procedure

For each reachable machine, collect:

### System Info
- Hostname, OS, kernel version
- Uptime
- Disk usage (warn if > 85%)
- Memory usage

### Tracked Software
- **OpenClaw**: version, gateway status, installed skills, cron jobs
- **Hermes Agent**: process running?, version, config
- **Docker**: containers running, images, compose stacks
- **Node.js**: version, global packages
- **Python**: version, pip packages
- **Tailscale**: version, SSH enabled?

### API Keys & Service Credentials
- Environment variables matching: `*KEY*`, `*TOKEN*`, `*SECRET*`, `*API*`, `*PRIVATE*`
- Service URLs (RPC endpoints, API endpoints, database URLs)
- Record key name and whether set — **never record key values**
- Track which services each machine has access to

### Cron Jobs
- User crontabs (`crontab -l`)
- System cron (`/etc/cron.d/`, systemd timers)
- OpenClaw cron jobs

### Available Updates
- Linux: `apt list --upgradable` / `apk version -l` / `dnf check-update`
- Windows: `winget upgrade --available`
- Node global packages: `npm outdated -g`
- Docker images: `docker images --filter "dangling=false" --format "{{.Repository}}:{{.Tag}}"` then check for newer tags

## Update Procedure

### Linux (Ubuntu/Debian)
```bash
sudo apt update && sudo apt upgrade -y
sudo apt autoremove -y
```

### Linux (Alpine)
```bash
apk update && apk upgrade
```

### Windows
```powershell
winget upgrade --all --accept-package-agreements --accept-source-agreements
```

### OpenClaw
```bash
npm update -g openclaw
openclaw gateway restart
```

### Docker Containers
```bash
docker compose pull && docker compose up -d
docker image prune -f
```

### Node.js Global
```bash
npm update -g
```

## Post-Update Verification

After any update, verify:

1. **Service restart** — confirm the service is running:
   ```bash
   systemctl status <service>   # systemd
   docker ps                    # Docker
   pgrep -f <process>           # process check
   ```

2. **Cron jobs** — verify all cron jobs are active:
   ```bash
   crontab -l                   # user crontab
   systemctl list-timers        # systemd timers
   openclaw cron list           # OpenClaw cron
   ```

3. **Health endpoints** — curl any known health URLs

4. **Log check** — recent errors in journalctl/docker logs

## Offline Machine Recheck

Machines that are offline or unreachable get periodic rechecks:

1. Every 30 minutes, run `tailscale status` to check if offline machines came online
2. When a previously-offline machine appears online, immediately run the full inventory + update cycle
3. Track recheck state in `memory/infrastructure-state.json`

## Tracking Format

All infrastructure data is stored in `memory/infrastructure-state.json`:

```json
{
  "lastFullScan": "2026-05-26T23:00:00Z",
  "machines": {
    "mcoversee": {
      "ip": "100.112.254.80",
      "os": "Alpine Linux 3.23",
      "online": true,
      "sshAccess": true,
      "lastScanned": "2026-05-26T23:00:00Z",
      "lastUpdated": "2026-05-26T23:00:00Z",
      "trackedSoftware": {
        "openclaw": { "version": "2026.5.22", "running": true },
        "hermes": { "version": null, "running": false }
      },
      "apiKeys": {
        "MCBORED_BASE_KEY": { "set": true, "service": "Base blockchain" },
        "MCBORED_MCCLAW_API_KEY": { "set": true, "service": "McClaw API", "valid": false },
        "MCBORED_TG_KEY": { "set": true, "service": "Telegram Bot" },
        "MCBORED_VENICE_KEY": { "set": true, "service": "Venice AI" }
      },
      "cronJobs": ["cron-health-monitor", "periodic-checks", "daily-backup"],
      "pendingUpdates": [],
      "notes": ""
    }
  },
  "offlineWatch": {
    "mcclaw": { "lastSeen": "2026-05-25T00:00:00Z", "recheckEvery": "30m" },
    "vaporwaves24": { "lastSeen": "2026-05-26T08:00:00Z", "recheckEvery": "30m" }
  }
}
```

## Cron Schedule

| Job | Schedule | Purpose |
|---|---|---|
| Infrastructure full scan | Every 6 hours | Inventory + update all reachable machines |
| Offline recheck | Every 30 minutes | Check if offline machines came back |
| Post-update verification | After every update | Confirm services + crons healthy |

## Security Notes

- **Never** log, store, or transmit API key values — only record whether they exist and are valid
- **Never** expose private SSH keys
- Use `--dry-run` or simulation flags where available before applying updates
- Always confirm destructive operations before executing
- Store the infrastructure state file locally only — do not commit sensitive data to GitHub

## GitHub Repository

The skill itself (this SKILL.md, scripts, and templates) is published as a public repo:
- **Repo**: `infrastructure-overseer`
- **Contents**: SKILL.md, scan scripts, state template, setup guide
- **No secrets in repo** — all credentials stay in env vars or local state files
