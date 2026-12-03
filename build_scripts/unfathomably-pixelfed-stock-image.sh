#!/usr/bin/env bash
# Project: Unfathomably stock peer qualification
# File: unfathomably-pixelfed-stock-image.sh
# Purpose: Build checksum-pinned Pixelfed source without a Git checkout.
# Responsibilities: Archive admission, bounded extraction and image provenance.
# This file does not patch peer application code or start/stop peer services.
set -euo pipefail

if [ "$#" -ne 4 ]; then
    printf 'Usage: %s archive sha256 revision new-source-directory\n' "$0" >&2
    exit 64
fi

ARCHIVE="$1"
ARCHIVE_SHA256="$2"
REVISION="$3"
SOURCE_DIR="$4"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROFILE="${PIXELFED_BUILD_PROFILE:-official}"
IMAGE="${PIXELFED_IMAGE:-unfathomably-pixelfed-stock:$REVISION}"

case "$PROFILE" in
    official|protocol) ;;
    *) printf 'Unknown Pixelfed build profile\n' >&2; exit 64 ;;
esac

python3 "$SCRIPT_DIR/unfathomably-stock-source-archive.py" \
    "$ARCHIVE" "$ARCHIVE_SHA256" "$REVISION" "pixelfed-$REVISION" \
    Dockerfile artisan composer.json composer.lock

if [ "${PIXELFED_VALIDATE_ONLY:-0}" = 1 ]; then
    exit 0
fi

if docker image inspect "$IMAGE" >/dev/null 2>&1; then
    labels="$(docker image inspect --format '{{json .Config.Labels}}' "$IMAGE")"
    if LABELS="$labels" python3 - "$REVISION" "$ARCHIVE_SHA256" "$PROFILE" <<'PY'
import json
import os
import sys

labels = json.loads(os.environ["LABELS"]) or {}
expected = dict(zip(["org.opencontainers.image.revision",
                     "org.unfathomably.stock.archive-sha256",
                     "org.unfathomably.stock.profile"], sys.argv[1:]))
raise SystemExit(0 if all(labels.get(key) == value for key, value in expected.items()) else 1)
PY
    then
        printf 'Reusing provenance-matched stock image: %s\n' "$IMAGE"
        exit 0
    elif [ "${PIXELFED_REBUILD:-0}" != 1 ]; then
        printf 'Cached image has different provenance; use a new tag or PIXELFED_REBUILD=1\n' >&2
        exit 1
    fi
fi

# This helper never removes a supplied directory. Its caller owns the staging
# lifecycle, and an existing directory must not silently become build input.
if [ -e "$SOURCE_DIR" ]; then
    printf 'Source directory already exists: %s\n' "$SOURCE_DIR" >&2
    exit 1
fi
mkdir -m 0700 -- "$SOURCE_DIR"
tar --extract --gzip --file "$ARCHIVE" --directory "$SOURCE_DIR" \
    --strip-components=1 --no-same-owner --no-same-permissions

dockerfile="$SOURCE_DIR/Dockerfile"
if [ "$PROFILE" = protocol ]; then
    dockerfile="$SCRIPT_DIR/unfathomably-pixelfed-protocol.Dockerfile"
fi

docker build --file "$dockerfile" --tag "$IMAGE" \
    --label "org.opencontainers.image.revision=$REVISION" \
    --label "org.unfathomably.stock.archive-sha256=$ARCHIVE_SHA256" \
    --label "org.unfathomably.stock.profile=$PROFILE" \
    "$SOURCE_DIR"

# end of unfathomably-pixelfed-stock-image.sh
