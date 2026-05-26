#!/bin/bash
# infrastructure-scan.sh — Scan a single machine via SSH
# Usage: ./infrastructure-scan.sh <user@ip> [ssh_key_path]
# Outputs structured text for the agent to parse

set -euo pipefail

TARGET="${1:?Usage: $0 user@ip [ssh_key]}"
KEY="${2:-~/.ssh/id_ed25519}"
SSH_OPTS="-o ConnectTimeout=10 -o StrictHostKeyChecking=accept-new -i $KEY"

echo "=== SCANNING $TARGET ==="

ssh $SSH_OPTS "$TARGET" bash -s << 'REMOTE_SCRIPT'

echo "HOSTNAME: $(hostname)"
echo "OS: $(cat /etc/os-release 2>/dev/null | grep PRETTY_NAME | cut -d= -f2 | tr -d '\"' || uname -s)"
echo "KERNEL: $(uname -r)"
echo "ARCH: $(uname -m)"
echo "UPTIME: $(uptime -p 2>/dev/null || uptime)"
echo "DISK_USAGE:"
df -h --total 2>/dev/null | tail -1 || df -h | tail -1
echo "MEMORY:"
free -h 2>/dev/null | head -2 || echo "N/A"

echo ""
echo "--- TRACKED SOFTWARE ---"

# OpenClaw
if command -v openclaw &>/dev/null; then
  echo "OPENCLAW_VERSION: $(openclaw --version 2>/dev/null || echo unknown)"
  echo "OPENCLAW_RUNNING: $(pgrep -c openclaw 2>/dev/null || echo 0)"
  echo "OPENCLAW_PATH: $(which openclaw)"
else
  echo "OPENCLAW: not installed"
fi

# Hermes Agent
if pgrep -f hermes &>/dev/null; then
  echo "HERMES_RUNNING: true"
  echo "HERMES_PROCS: $(pgrep -af hermes 2>/dev/null | head -5)"
else
  echo "HERMES: not running"
fi
if command -v hermes &>/dev/null; then
  echo "HERMES_VERSION: $(hermes --version 2>/dev/null || echo unknown)"
  echo "HERMES_PATH: $(which hermes)"
fi

# Docker
if command -v docker &>/dev/null; then
  echo "DOCKER: installed"
  echo "DOCKER_CONTAINERS:"
  docker ps --format '{{.Names}}\t{{.Image}}\t{{.Status}}' 2>/dev/null || echo "cannot list"
else
  echo "DOCKER: not installed"
fi

# Node.js
if command -v node &>/dev/null; then
  echo "NODE_VERSION: $(node --version)"
  echo "NPM_GLOBAL:"
  npm ls -g --depth=0 2>/dev/null | tail -n +2 | head -20
fi

# Python
if command -v python3 &>/dev/null; then
  echo "PYTHON_VERSION: $(python3 --version)"
fi

# Tailscale
if command -v tailscale &>/dev/null; then
  echo "TAILSCALE_VERSION: $(tailscale version 2>/dev/null | head -1)"
  echo "TAILSCALE_SSH: $(tailscale status --json 2>/dev/null | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d.get("CurrentTailnet",{}).get("ACL",{}).get("SSH",[]))' 2>/dev/null || echo unknown)"
fi

echo ""
echo "--- API KEYS & SERVICES ---"
# List env var names that look like keys/tokens — NEVER print values
env | grep -iE '(KEY|TOKEN|SECRET|API|PRIVATE|AUTH|CREDENTIAL)' | sed 's/=.*/=SET/' | sort
echo "SERVICE_URLS:"
env | grep -iE '(URL|HOST|PORT|ENDPOINT)' | grep -iE '(API|RPC|DATABASE|REDIS|MONGO|POSTGRES)' | sed 's/=.*/=SET/' | sort

echo ""
echo "--- CRON JOBS ---"
echo "USER_CRON:"
crontab -l 2>/dev/null || echo "none"
echo "SYSTEM_CRON:"
ls /etc/cron.d/ 2>/dev/null || echo "none"
echo "SYSTEMD_TIMERS:"
systemctl list-timers --no-pager 2>/dev/null | head -15 || echo "no systemd"

echo ""
echo "--- AVAILABLE UPDATES ---"
if command -v apt &>/dev/null; then
  apt list --upgradable 2>/dev/null | head -20
elif command -v apk &>/dev/null; then
  apk version -l 2>/dev/null | grep -v "=" | head -20
elif command -v dnf &>/dev/null; then
  dnf check-update 2>/dev/null | head -20
else
  echo "unknown package manager"
fi

echo ""
echo "--- RECENT ERRORS ---"
journalctl -p err --since "1 hour ago" --no-pager 2>/dev/null | tail -10 || echo "no journalctl"

REMOTE_SCRIPT

echo "=== SCAN COMPLETE ==="
