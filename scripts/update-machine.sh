#!/bin/bash
# update-machine.sh — Apply updates to a machine via SSH
# Usage: ./update-machine.sh <user@ip> [ssh_key_path] [--dry-run]

set -euo pipefail

TARGET="${1:?Usage: $0 user@ip [ssh_key] [--dry-run]}"
KEY="${2:-~/.ssh/id_ed25519}"
DRY_RUN=false
[[ "${3:-}" == "--dry-run" ]] && DRY_RUN=true

SSH_OPTS="-o ConnectTimeout=10 -o StrictHostKeyChecking=accept-new -i $KEY"

echo "=== UPDATING $TARGET (dry_run=$DRY_RUN) ==="

ssh $SSH_OPTS "$TARGET" bash -s << REMOTE_SCRIPT
set -e
DRY_RUN=$DRY_RUN

run_cmd() {
  if [ "\$DRY_RUN" = "true" ]; then
    echo "[DRY-RUN] \$*"
  else
    echo "[RUNNING] \$*"
    eval "\$@"
  fi
}

echo "--- Detecting package manager ---"
if command -v apt &>/dev/null; then
  PKG_MANAGER="apt"
  echo "Package manager: apt (Ubuntu/Debian)"
  run_cmd "sudo apt update"
  run_cmd "sudo apt upgrade -y"
  run_cmd "sudo apt autoremove -y"
elif command -v apk &>/dev/null; then
  PKG_MANAGER="apk"
  echo "Package manager: apk (Alpine)"
  run_cmd "apk update"
  run_cmd "apk upgrade"
elif command -v dnf &>/dev/null; then
  PKG_MANAGER="dnf"
  echo "Package manager: dnf (Fedora/RHEL)"
  run_cmd "sudo dnf upgrade -y"
  run_cmd "sudo dnf autoremove -y"
else
  echo "Unknown package manager, skipping system updates"
fi

echo "--- Updating Node.js global packages ---"
if command -v npm &>/dev/null; then
  run_cmd "npm update -g"
fi

echo "--- Updating OpenClaw ---"
if command -v openclaw &>/dev/null; then
  run_cmd "npm update -g openclaw"
  echo "OpenClaw version after update:"
  openclaw --version 2>/dev/null || echo "check failed"
fi

echo "--- Updating Docker images ---"
if command -v docker &>/dev/null; then
  # Find docker compose files
  for compose_file in \$(find / -name "docker-compose.yml" -o -name "compose.yml" 2>/dev/null | head -10); do
    echo "Found compose file: \$compose_file"
    dir=\$(dirname "\$compose_file")
    run_cmd "cd \$dir && docker compose pull"
    run_cmd "cd \$dir && docker compose up -d"
  done
  run_cmd "docker image prune -f"
fi

echo "=== UPDATE COMPLETE ==="
REMOTE_SCRIPT
