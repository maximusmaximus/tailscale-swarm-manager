#!/bin/bash
# verify-machine.sh — Verify services and cron jobs after updates
# Usage: ./verify-machine.sh <user@ip> [ssh_key_path]

set -euo pipefail

TARGET="${1:?Usage: $0 user@ip [ssh_key]}"
KEY="${2:-~/.ssh/id_ed25519}"
SSH_OPTS="-o ConnectTimeout=10 -o StrictHostKeyChecking=accept-new -i $KEY"

echo "=== VERIFYING $TARGET ==="

ssh $SSH_OPTS "$TARGET" bash -s << 'REMOTE_SCRIPT'

FAILURES=0

echo "--- Service Health ---"

# OpenClaw
if command -v openclaw &>/dev/null; then
  if pgrep -f openclaw &>/dev/null; then
    echo "✅ OpenClaw is running (PID: $(pgrep -f openclaw | head -1))"
  else
    echo "❌ OpenClaw NOT running!"
    FAILURES=$((FAILURES + 1))
  fi
fi

# Hermes
if command -v hermes &>/dev/null; then
  if pgrep -f hermes &>/dev/null; then
    echo "✅ Hermes is running (PID: $(pgrep -f hermes | head -1))"
  else
    echo "❌ Hermes NOT running!"
    FAILURES=$((FAILURES + 1))
  fi
fi

# Docker containers
if command -v docker &>/dev/null; then
  EXITED=$(docker ps -a --filter "status=exited" -q 2>/dev/null | wc -l)
  RESTARTING=$(docker ps -a --filter "status=restarting" -q 2>/dev/null | wc -l)
  if [ "$RESTARTING" -gt 0 ]; then
    echo "❌ $RESTARTING Docker container(s) in restart loop!"
    docker ps -a --filter "status=restarting" --format "{{.Names}}: {{.Status}}"
    FAILURES=$((FAILURES + RESTARTING))
  else
    echo "✅ All Docker containers stable"
  fi
  if [ "$EXITED" -gt 0 ]; then
    echo "⚠️  $EXITED Docker container(s) exited (may be intentional)"
    docker ps -a --filter "status=exited" --format "{{.Names}}: {{.Status}}"
  fi
fi

# Tailscale
if command -v tailscale &>/dev/null; then
  TS_STATUS=$(tailscale status --json 2>/dev/null | python3 -c "import json,sys; d=json.load(sys.stdin); print(d.get('BackendState','unknown'))" 2>/dev/null || echo "unknown")
  if [ "$TS_STATUS" = "Running" ]; then
    echo "✅ Tailscale connected"
  else
    echo "❌ Tailscale state: $TS_STATUS"
    FAILURES=$((FAILURES + 1))
  fi
fi

echo ""
echo "--- Cron Jobs ---"
echo "User crontab:"
if crontab -l 2>/dev/null | grep -v '^#' | grep -v '^$' | grep -q .; then
  crontab -l 2>/dev/null | grep -v '^#' | grep -v '^$'
  echo "✅ User cron jobs present"
else
  echo "⚠️  No user cron jobs (may be intentional)"
fi

echo "Systemd timers:"
if systemctl list-timers --no-pager 2>/dev/null | grep -q "n/a"; then
  echo "⚠️  No systemd timers (may use cron instead)"
elif command -v systemctl &>/dev/null; then
  FAILED_TIMERS=$(systemctl list-timers --failed --no-pager 2>/dev/null | grep -c "failed" || echo 0)
  if [ "$FAILED_TIMERS" -gt 0 ]; then
    echo "❌ $FAILED_TIMERS failed systemd timers!"
    FAILURES=$((FAILURES + FAILED_TIMERS))
  else
    echo "✅ All systemd timers OK"
  fi
fi

echo ""
echo "--- Recent Errors (last 30 min) ---"
RECENT_ERRORS=$(journalctl -p err --since "30 min ago" --no-pager 2>/dev/null | tail -5)
if [ -n "$RECENT_ERRORS" ]; then
  echo "⚠️  Recent errors found:"
  echo "$RECENT_ERRORS"
else
  echo "✅ No recent errors"
fi

echo ""
if [ $FAILURES -eq 0 ]; then
  echo "✅ ALL CHECKS PASSED"
else
  echo "❌ $FAILURES FAILURE(S) DETECTED"
fi

REMOTE_SCRIPT

echo "=== VERIFICATION COMPLETE ==="
