#!/usr/bin/env bash
# Unfathomably HA
# ----------------
#
# File: unfathomably-caddy-spare-watch.sh
#
# Purpose:
#   Report a persistent caddy-c outage even when that guest cannot report its
#   own Keepalived state to the administrator chat alert endpoint.
#
# Responsibilities:
#   - run only on the Caddy node that currently owns the public VIP
#   - require three failed spare health checks before reporting a fault
#   - retry an undelivered fault without repeating one already accepted
#
# This file intentionally does NOT change VRRP state or restart caddy-c.

set -euo pipefail
umask 077

case "$(hostname -s)" in
  caddy-a | caddy-b) ;;
  *) exit 1 ;;
esac

# The current VIP holder is the sole reporter. A standby proxy takes over this
# duty automatically when it acquires the VIP; duplicate chat alerts are avoided.
if ! ip -4 -o addr show dev eth0 | grep -Fq 'inet 192.168.250.21/'; then
  exit 0
fi

if [[ -e /run/unfathomably-ha-maintenance ]]; then
  exit 0
fi

state_dir=/var/lib/unfathomably-ha-alert
state_file="$state_dir/caddy-c-watch.state"
mkdir -p -m 0700 "$state_dir"

state=healthy
failures=0
if [[ -r "$state_file" ]]; then
  read -r state failures < "$state_file" || true
fi

if [[ ! "$failures" =~ ^[0-3]$ ]]; then
  state=healthy
  failures=0
fi

write_state() {
  local temporary
  temporary=$(mktemp "$state_dir/.caddy-c-watch.XXXXXX")
  printf '%s %s\n' "$1" "$2" > "$temporary"
  mv -f -- "$temporary" "$state_file"
}

report_fault() {
  local endpoint
  # The existing proxy callback uses this same protected token and endpoint
  # list. The BE independently checks both the source address and node name.
  source /etc/unfathomably/ha-alert.env
  [[ -n "${UNFATHOMABLY_ALERT_TOKEN:-}" ]]
  [[ -n "${UNFATHOMABLY_ALERT_ENDPOINTS:-}" ]]

  # The environment file deliberately contains a space-separated list of
  # private BE addresses so either application node can accept the report.
  for endpoint in $UNFATHOMABLY_ALERT_ENDPOINTS; do
    case "$endpoint" in
      http://192.168.250.41:4000 | http://192.168.250.68:4000) ;;
      *) continue ;;
    esac

    if curl --noproxy '*' --fail --silent --connect-timeout 2 --max-time 5 \
      --output /dev/null \
      --header "Authorization: Bearer $UNFATHOMABLY_ALERT_TOKEN" \
      --header 'Content-Type: application/json' \
      --data '{"event":"proxy_state","node":"caddy-c","state":"FAULT","planned":false}' \
      "$endpoint/internal/ha-alert"; then
      return 0
    fi
  done

  return 1
}

if curl --noproxy '*' --fail --silent --connect-timeout 2 --max-time 3 \
  --output /dev/null http://192.168.250.59/healthz; then
  if [[ "$state" == alerted ]]; then
    logger -t unfathomably-caddy-spare-watch 'caddy-c health recovered'
  fi
  write_state healthy 0
  exit 0
fi

if [[ "$state" == alerted ]]; then
  exit 0
fi

failures=$((failures + 1))
if ((failures < 3)); then
  write_state pending "$failures"
  exit 0
fi

if report_fault; then
  write_state alerted 3
  logger -t unfathomably-caddy-spare-watch 'caddy-c fault accepted by administrator alert endpoint'
else
  # Hold at two so the next timer run retries delivery without creating a
  # high-volume local log or losing the alarm while the BE is unavailable.
  write_state pending 2
fi

# end of unfathomably-caddy-spare-watch.sh
