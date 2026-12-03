#!/usr/bin/env bash
# Project: Unfathomably replicated local media
# File: unfathomably-media-sync-ignore.sh
# Purpose: Keep private upload work and migration recovery out of replication.
# Responsibilities: Validate a marked root and preserve operator ignore rules.
# Excludes: Media deletion, service restarts, root discovery and cloud migration.
set -euo pipefail

check=false
if [[ ${1:-} == --check ]]; then check=true; shift; fi
if [[ $# != 1 || $1 != /* ]]; then
  printf 'Usage: %s [--check] /absolute/media/root\n' "$0" >&2
  exit 2
fi
root=$(realpath -e -- "$1")
if [[ $root == / || ! -d $root || ! -e $root/.stfolder ]]; then
  printf 'Refusing an unmarked or unsafe media root: %s\n' "$root" >&2
  exit 2
fi
ignore=$root/.stignore
if [[ -L $ignore || ( -e $ignore && ! -f $ignore ) ]]; then
  printf 'Refusing a non-regular ignore file: %s\n' "$ignore" >&2
  exit 2
fi
# Keep parsing and replacement bounded even if an operator file is corrupt.
if [[ -f $ignore && $(stat -c '%s' -- "$ignore") -gt 1048576 ]]; then
  printf 'Ignore file exceeds the one-MiB safety limit\n' >&2
  exit 2
fi
header='// Unfathomably private media work files.'
prefix() {
  printf '%s\n%s\n%s\n' "$header" '.unfathomably-upload-*' '.unfathomably-migration-*'
}
if [[ -f $ignore ]] && cmp -s <(prefix) <(head -n 3 -- "$ignore"); then
  printf 'Private media exclusions already installed\n'
  exit 0
fi
if $check; then
  printf 'Private media exclusions need installation\n' >&2
  exit 1
fi

# Syncthing uses first-match precedence. Required private exclusions must come
# before existing broad allow rules, which otherwise could re-enable stages.
# This short-lived config temporary is not retained recovery data.
temporary=$(mktemp "$root/.syncthing.unfathomably-ignore.XXXXXX")
trap 'rm -f -- "$temporary"' EXIT
prefix >"$temporary"
if [[ -f $ignore ]]; then
  cat -- "$ignore" >>"$temporary"
  chmod --reference="$ignore" -- "$temporary"
  chown --reference="$ignore" -- "$temporary"
else
  chmod 0640 -- "$temporary"
  chown --reference="$root" -- "$temporary"
fi
mv -T -- "$temporary" "$ignore"
printf 'Installed private media exclusions in %s\n' "$ignore"
# End of unfathomably-media-sync-ignore.sh
