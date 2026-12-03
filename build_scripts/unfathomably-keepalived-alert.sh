#!/bin/sh
#
# Unfathomably HA Keepalived alert reporter
# -----------------------------------------
#
# File: unfathomably-keepalived-alert.sh
#
# Purpose:
#   Report meaningful public VIP ownership transitions to Unfathomably BE.
#
# This script intentionally does not control Keepalived, move the VIP, expose
# its bearer token in process arguments, or alert on its initial baseline.

set -eu

umask 077

STATE=${1:-}
ENV_FILE=${UNFATHOMABLY_ALERT_ENV:-/etc/unfathomably/ha-alert.env}
STATE_DIRECTORY=${UNFATHOMABLY_ALERT_STATE_DIRECTORY:-/var/lib/unfathomably-ha-alert}
STATE_FILE="${STATE_DIRECTORY}/keepalived.state"
PENDING_FILE="${STATE_DIRECTORY}/keepalived.pending"
LOCK_FILE="${STATE_DIRECTORY}/keepalived.lock"
MAINTENANCE_FILE=${UNFATHOMABLY_ALERT_MAINTENANCE_FILE:-/run/unfathomably-ha-maintenance}

case "$STATE" in
    MASTER|BACKUP|FAULT|RETRY) ;;
    *) exit 64 ;;
esac

if [ ! -r "$ENV_FILE" ]; then
    logger -t unfathomably-ha-alert "protected alert environment is unavailable"
    exit 1
fi

# shellcheck disable=SC1090
. "$ENV_FILE"

: "${UNFATHOMABLY_ALERT_NODE:?missing alert node}"
: "${UNFATHOMABLY_ALERT_TOKEN:?missing alert token}"
: "${UNFATHOMABLY_ALERT_ENDPOINTS:?missing alert endpoints}"

case "$UNFATHOMABLY_ALERT_NODE" in
    *[!A-Za-z0-9_.-]*|'') exit 64 ;;
esac

if [ "${#UNFATHOMABLY_ALERT_TOKEN}" -lt 32 ]; then
    logger -t unfathomably-ha-alert "configured alert token is too short"
    exit 1
fi

install -d -m 0700 "$STATE_DIRECTORY"
exec 9>"$LOCK_FILE"

if ! flock -w 10 9; then
    logger -t unfathomably-ha-alert "could not lock the proxy alert state"
    exit 1
fi

PREVIOUS=
if [ -r "$STATE_FILE" ]; then
    PREVIOUS=$(cat "$STATE_FILE")
fi

if [ "$STATE" != "RETRY" ]; then
    TEMPORARY="${STATE_FILE}.$$"
    printf '%s\n' "$STATE" >"$TEMPORARY"
    chmod 0600 "$TEMPORARY"
    mv -f "$TEMPORARY" "$STATE_FILE"

    if [ -n "$PREVIOUS" ] && [ "$PREVIOUS" != "$STATE" ]; then
        if [ -e "$MAINTENANCE_FILE" ]; then
            logger -t unfathomably-ha-alert "suppressed planned ${PREVIOUS}-to-${STATE} transition"
        elif [ "$STATE" != "BACKUP" ]; then
            TEMPORARY="${PENDING_FILE}.$$"
            printf '%s\n' "$STATE" >"$TEMPORARY"
            chmod 0600 "$TEMPORARY"
            mv -f "$TEMPORARY" "$PENDING_FILE"
        fi
    fi
fi

if [ -e "$MAINTENANCE_FILE" ] || [ ! -r "$PENDING_FILE" ]; then
    exit 0
fi

PENDING=$(cat "$PENDING_FILE")
case "$PENDING" in
    MASTER|FAULT) ;;
    *) logger -t unfathomably-ha-alert "invalid pending proxy alert state"; exit 1 ;;
esac

HEADER_FILE=$(mktemp "${STATE_DIRECTORY}/header.XXXXXX")
trap 'rm -f "$HEADER_FILE"' EXIT HUP INT TERM
printf 'Authorization: Bearer %s\n' "$UNFATHOMABLY_ALERT_TOKEN" >"$HEADER_FILE"

PAYLOAD=$(printf \
    '{"event":"proxy_state","node":"%s","state":"%s","planned":false}' \
    "$UNFATHOMABLY_ALERT_NODE" "$PENDING")

DELIVERED=false

for ENDPOINT in $UNFATHOMABLY_ALERT_ENDPOINTS; do
    case "$ENDPOINT" in
        http://192.168.250.*:4000) ;;
        *) continue ;;
    esac

    if curl --fail --silent --output /dev/null \
        --connect-timeout 1 --max-time 3 \
        --header "@${HEADER_FILE}" \
        --header 'Content-Type: application/json' \
        --data "$PAYLOAD" \
        "${ENDPOINT}/internal/ha-alert"
    then
        DELIVERED=true
        break
    fi
done

if [ "$DELIVERED" != true ]; then
    if [ "$STATE" != "RETRY" ]; then
        logger -t unfathomably-ha-alert "queued ${PENDING} transition until a backend is available"
    fi
    exit 0
fi

rm -f "$PENDING_FILE"
logger -t unfathomably-ha-alert "reported queued ${PENDING} transition"

# end of unfathomably-keepalived-alert.sh
