#!/usr/bin/env bash
# Unfathomably HA
# ----------------
#
# File: unfathomably-keepalived-boot-wait.sh
#
# Purpose:
#   Avoid reporting a proxy fault during the few seconds between a guest boot
#   and its local Caddy health endpoint becoming ready.
#
# Responsibilities:
#   - wait briefly for the same /healthz endpoint Keepalived tracks
#   - let Keepalived start after the wait even if Caddy remains unhealthy
#
# This file intentionally does NOT suppress a real Caddy fault or claim a VIP.

set -euo pipefail

case "$(hostname -s)" in
  caddy-a | caddy-b | caddy-c) ;;
  *) exit 1 ;;
esac

for attempt in $(seq 1 10); do
  if curl --noproxy '*' --fail --silent --connect-timeout 1 --max-time 1 \
    --output /dev/null http://127.0.0.1/healthz; then
    exit 0
  fi
  sleep 1
done

# Starting Keepalived after the bounded wait preserves its FAULT callback if
# Caddy is genuinely broken. Its tracked script still prevents VIP ownership.
logger -t unfathomably-keepalived-boot-wait \
  'Caddy health did not recover during boot grace; starting Keepalived fault tracking'
exit 0

# end of unfathomably-keepalived-boot-wait.sh
