#!/usr/bin/env bash

#
# Project: Unfathomably release tooling
# ------------------------------------------------------------
#
# File: unfathomably-release-build.sh
#
# Purpose:
#
#   Build and package the production Mix release in a non-production builder.
#
# Responsibilities:
#
#   * verify and stage the checksum-pinned pc 1.15.0 Rebar provider
#   * run the strict production compile and no-start runtime probes
#   * assemble a release without bundling the build-only config fixture
#   * retain the release tree, changelogs, assets, and a content manifest
#
# This file intentionally does NOT contain:
#
#   * production deployment or database migration logic
#   * dependency selection or lockfile updates
#   * production secrets or a replacement for runtime configuration
#

set -Eeuo pipefail

readonly PC_VERSION="1.15.0"
readonly PC_ARCHIVE_SHA256="4c0fad4f6437cae353d517da218fe78347b8ffa44b9817887494caaae54595b3"
readonly PC_CONTENTS_SHA256="d1efd1952ec32b9931964890ace40c4766f197d902c790db58742e5713cf0e8a"
readonly QA_CONFIG_FIXTURE_SHA256="6d1764ab98a9cf17bda0ab599a34349b8a750596b69df485a78661a942df6014"
readonly QA_SYSLOG_DRIVER_SHA256="8a14e8391b3e94ae89ed872e0fba9d34264d21c0fbe4a188cd10c032529003c1"

fail() {
    local status="$1"
    shift
    printf 'release build failed: %s\n' "$*" >&2
    exit "$status"
}

hash_file() {
    sha256sum -- "$1" | cut -d ' ' -f 1
}

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DEFAULT_PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"
PROJECT_ROOT="$(realpath -- "${UNFATHOMABLY_PROJECT_ROOT:-$DEFAULT_PROJECT_ROOT}")"
CHANGELOG_ROOT="$(realpath -- "${UNFATHOMABLY_CHANGELOG_ROOT:-$PROJECT_ROOT}")"

if [[ $# -gt 1 ]]; then
    fail 64 'usage: unfathomably-release-build.sh [release-output-directory]'
fi

RELEASE_PATH="${1:-${UNFATHOMABLY_RELEASE_PATH:-$PROJECT_ROOT/release}}"
if [[ $RELEASE_PATH != /* ]]; then
    RELEASE_PATH="$PROJECT_ROOT/$RELEASE_PATH"
fi
RELEASE_PATH="$(realpath -m -- "$RELEASE_PATH")"
PACKAGE_PATH="${RELEASE_PATH}.tar.gz"
MANIFEST_PATH="${RELEASE_PATH}.manifest.tsv"
PACKAGE_HASH_PATH="${PACKAGE_PATH}.sha256"

for output in "$RELEASE_PATH" "$PACKAGE_PATH" "$MANIFEST_PATH" "$PACKAGE_HASH_PATH"; do
    [[ ! -e $output && ! -L $output ]] || fail 73 "refusing to overwrite existing output: $output"
done

[[ -f "$PROJECT_ROOT/mix.exs" && -f "$PROJECT_ROOT/mix.lock" ]] || fail 66 'project Mix inputs are missing'
[[ -f "$PROJECT_ROOT/build_scripts/unfathomably-runtime-check.exs" ]] || fail 66 'no-start runtime probe is missing'
[[ -f "$PROJECT_ROOT/build_scripts/unfathomably-native-driver-check.exs" ]] || fail 66 'native driver probe is missing'
[[ -f "$PROJECT_ROOT/installation/pleroma.nginx" ]] || fail 66 'release nginx configuration input is missing'

MIX_EXS_BEFORE="$(hash_file "$PROJECT_ROOT/mix.exs")"
MIX_LOCK_BEFORE="$(hash_file "$PROJECT_ROOT/mix.lock")"
RUNTIME_CHECK_BEFORE="$(hash_file "$PROJECT_ROOT/build_scripts/unfathomably-runtime-check.exs")"
DRIVER_CHECK_BEFORE="$(hash_file "$PROJECT_ROOT/build_scripts/unfathomably-native-driver-check.exs")"
NGINX_CONFIG_BEFORE="$(hash_file "$PROJECT_ROOT/installation/pleroma.nginx")"
MIX_ENV=prod
export MIX_ENV

MIX_BUILD_PATH="${MIX_BUILD_PATH:-$PROJECT_ROOT/_build/prod}"
if [[ $MIX_BUILD_PATH != /* ]]; then
    MIX_BUILD_PATH="$PROJECT_ROOT/$MIX_BUILD_PATH"
fi
MIX_BUILD_PATH="$(realpath -m -- "$MIX_BUILD_PATH")"
export MIX_BUILD_PATH
mkdir -p -- "$MIX_BUILD_PATH"

RUN_ID="${UNFATHOMABLY_RELEASE_BUILD_ID:-${CI_JOB_ID:-$(date -u +%Y%m%dT%H%M%SZ)-$$}}"
[[ $RUN_ID =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,79}$ ]] || fail 64 'invalid release build identifier'
WORK_ROOT="$MIX_BUILD_PATH/unfathomably-release-builder/$RUN_ID"
[[ ! -e $WORK_ROOT && ! -L $WORK_ROOT ]] || fail 73 "release build work path already exists: $WORK_ROOT"
mkdir -p -- "$WORK_ROOT/configs" "$WORK_ROOT/checkouts"

if [[ -z ${MIX_DEPS_PATH:-} ]]; then
    MIX_DEPS_PATH="$PROJECT_ROOT/deps"
fi
export MIX_DEPS_PATH
MIX_HOME="${MIX_HOME:-${HOME:?HOME is required}/.mix}"
HEX_HOME="${HEX_HOME:-${HOME:?HOME is required}/.hex}"
export MIX_HOME HEX_HOME

PC_ARCHIVE="${UNFATHOMABLY_PC_ARCHIVE:-}"
if [[ -z $PC_ARCHIVE ]]; then
    for candidate in \
        "$MIX_BUILD_PATH/evidence/pc-$PC_VERSION.tar" \
        "$HEX_HOME/packages/hexpm/pc-$PC_VERSION.tar"; do
        if [[ -f $candidate ]]; then
            PC_ARCHIVE="$candidate"
            break
        fi
    done
fi
if [[ -z $PC_ARCHIVE ]]; then
    [[ ${HEX_OFFLINE:-0} != 1 ]] || fail 69 'pinned pc archive is absent while Hex is offline'
    command -v curl >/dev/null 2>&1 || fail 69 'pinned pc archive is absent and curl is unavailable'
    PC_ARCHIVE="$WORK_ROOT/pc-$PC_VERSION.tar"
    curl --fail --location --silent --show-error --retry 2 --connect-timeout 10 --max-time 60 \
        "https://repo.hex.pm/tarballs/pc-$PC_VERSION.tar" --output "$PC_ARCHIVE"
fi
[[ -f $PC_ARCHIVE ]] || fail 66 'pinned pc archive was not found'
[[ $(hash_file "$PC_ARCHIVE") == "$PC_ARCHIVE_SHA256" ]] || fail 65 'pc 1.15.0 archive checksum mismatch'

PC_CONTENTS="$WORK_ROOT/pc-$PC_VERSION-contents.tar.gz"
tar -xOf "$PC_ARCHIVE" contents.tar.gz >"$PC_CONTENTS" || fail 65 'could not read pc archive contents'
[[ $(hash_file "$PC_CONTENTS") == "$PC_CONTENTS_SHA256" ]] || fail 65 'pc 1.15.0 contents checksum mismatch'
PC_CHECKOUTS_DIR="$WORK_ROOT/checkouts"
mkdir -p -- "$PC_CHECKOUTS_DIR/pc"
tar -xzf "$PC_CONTENTS" -C "$PC_CHECKOUTS_DIR/pc" || fail 65 'could not unpack pc 1.15.0'
[[ -f "$PC_CHECKOUTS_DIR/pc/src/pc.app.src" ]] || fail 65 'pc checkout is incomplete'
grep -Eq 'vsn[[:space:]]*,[[:space:]]*"1\.15\.0"' "$PC_CHECKOUTS_DIR/pc/src/pc.app.src" || fail 65 'pc checkout version mismatch'

REBAR_WRAPPER="$WORK_ROOT/rebar3-pc-wrapper"
cat >"$REBAR_WRAPPER" <<'WRAPPER'
#!/usr/bin/env bash
set -Eeuo pipefail

fail() {
    local status="$1"
    shift
    printf 'pinned Rebar provider failed: %s\n' "$*" >&2
    exit "$status"
}

REAL_REBAR="${UNFATHOMABLY_REAL_REBAR3:-}"
if [[ -z $REAL_REBAR ]]; then
    REAL_REBAR="$(command -v rebar3 || true)"
fi
if [[ -z $REAL_REBAR ]]; then
    MIX_TOOL_HOME="${MIX_HOME:-${HOME:?HOME is required}/.mix}"
    shopt -s nullglob
    rebar_candidates=("$MIX_TOOL_HOME"/elixir/*/rebar3 "$MIX_TOOL_HOME"/rebar3)
    if [[ ${#rebar_candidates[@]} == 1 ]]; then
        REAL_REBAR="${rebar_candidates[0]}"
    else
        fail 69 'could not resolve exactly one installed Rebar3 executable'
    fi
fi
[[ -x $REAL_REBAR ]] || fail 69 'resolved Rebar3 is not executable'

PC_CHECKOUTS_DIR="${UNFATHOMABLY_PC_CHECKOUTS_DIR:-${REBAR_CHECKOUTS_DIR:-}}"
[[ -n $PC_CHECKOUTS_DIR && -f "$PC_CHECKOUTS_DIR/pc/src/pc.app.src" ]] || \
    fail 65 'verified pc checkout is unavailable'
grep -Eq 'vsn[[:space:]]*,[[:space:]]*"1\.15\.0"' "$PC_CHECKOUTS_DIR/pc/src/pc.app.src" || \
    fail 65 'pc checkout is not version 1.15.0'

if [[ -z ${REBAR_CONFIG:-} || ! -f $REBAR_CONFIG ]]; then
    exec "$REAL_REBAR" "$@"
fi

# Mix versions render the same syslog plugin differently. Match its stable
# provider and driver terms, then pin the bare plugin declaration at runtime.
config_compact="$(tr -d '[:space:]' <"$REBAR_CONFIG")"
case "$config_compact" in
    *'{plugins,[pc]}.'*)
        plugin_style=bare
        ;;
    *'{plugins,[{pc,"1.15.0"}]}.'*)
        plugin_style=pinned
        ;;
    *'{plugins,'*'pc'*'}.'*)
        fail 65 'generated Rebar config requests an unexpected pc plugin declaration'
        ;;
    *)
        exec "$REAL_REBAR" "$@"
        ;;
esac

[[ $config_compact == *'{provider_hooks,'*'{compile,{pc,compile}}'* ]] || \
    fail 65 'pc provider compile hook is absent from generated Rebar config'
[[ $config_compact == *'priv/syslog_drv.so'* ]] || \
    fail 65 'syslog driver artifact is absent from generated Rebar config'

REBAR_WORK_ROOT="${UNFATHOMABLY_REBAR_WORK_ROOT:?Rebar work root is required}"
mkdir -p -- "$REBAR_WORK_ROOT/configs"
config_overlay="$(mktemp "$REBAR_WORK_ROOT/configs/syslog.XXXXXX")"
if [[ $plugin_style == bare ]]; then
    perl -0pe 's/\{\s*plugins\s*,\s*\[\s*pc\s*\]\s*\}/\{plugins,[\{pc,"1.15.0"\}]\}/' \
        "$REBAR_CONFIG" >"$config_overlay"
else
    cp -- "$REBAR_CONFIG" "$config_overlay"
fi

# Discard any generated relative checkout path and use the fresh verified
# checkout for this build. The generated config itself is not hash-pinned.
perl -0pi -e 's/\{checkouts_dir,\s*"(?:\\.|[^"\\])*"\}\.//g' "$config_overlay"
config_compact_overlay="$(tr -d '[:space:]' <"$config_overlay")"
[[ $config_compact_overlay == *'{plugins,[{pc,"1.15.0"}]}'* ]] || \
    fail 65 'Rebar plugin declaration was not pinned to pc 1.15.0'
[[ $config_compact_overlay != *'{plugins,[pc]}'* ]] || \
    fail 65 'bare Rebar pc plugin declaration remains after repair'
[[ $config_compact_overlay != *'{checkouts_dir,'* ]] || \
    fail 65 'generated checkout path uses an unsupported Rebar term'
checkout_term="$(printf '%s' "$PC_CHECKOUTS_DIR" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g')"
[[ $checkout_term != *$'\n'* ]] || fail 65 'Rebar checkout path contains a newline'
printf '\n{checkouts_dir,"%s"}.\n' "$checkout_term" >>"$config_overlay"

export REBAR_CONFIG="$config_overlay"
export REBAR_CHECKOUTS_DIR="$PC_CHECKOUTS_DIR"
export REBAR_BASE_DIR="${REBAR_BASE_DIR:-$UNFATHOMABLY_REBAR_WORK_ROOT/base}"
export REBAR_GLOBAL_CACHE_DIR="${REBAR_GLOBAL_CACHE_DIR:-$UNFATHOMABLY_REBAR_WORK_ROOT/cache}"

if [[ -n ${UNFATHOMABLY_SYSLOG_SOURCE_DIR:-} ]]; then
    [[ -d $UNFATHOMABLY_SYSLOG_SOURCE_DIR ]] || fail 66 'selected syslog source directory is missing'
    cd -- "$UNFATHOMABLY_SYSLOG_SOURCE_DIR"
fi

generated_config_hash="$(sha256sum -- "$REBAR_CONFIG" | cut -d ' ' -f 1)"
printf 'pinned_pc=1.15.0 generated_config_sha256=%s\n' "$generated_config_hash" >&2
"$REAL_REBAR" "$@"
status=$?
rm -f -- "$config_overlay"
exit "$status"
WRAPPER
chmod 0700 -- "$REBAR_WRAPPER"

export UNFATHOMABLY_PC_CHECKOUTS_DIR="$PC_CHECKOUTS_DIR"
export UNFATHOMABLY_PC_ARCHIVE="$PC_ARCHIVE"
export UNFATHOMABLY_REBAR_WORK_ROOT="$WORK_ROOT/rebar"
mkdir -p -- "$UNFATHOMABLY_REBAR_WORK_ROOT"
if [[ -d "$MIX_BUILD_PATH/deps-overlay/syslog" ]]; then
    export UNFATHOMABLY_SYSLOG_SOURCE_DIR="$MIX_BUILD_PATH/deps-overlay/syslog"
elif [[ -d "$MIX_DEPS_PATH/syslog" ]]; then
    export UNFATHOMABLY_SYSLOG_SOURCE_DIR="$MIX_DEPS_PATH/syslog"
fi

CONFIG_SECRET="$PROJECT_ROOT/config/prod.secret.exs"
FIXTURE_CREATED=0
FIXTURE_CONTENT=$'# Build-only QA placeholder; no operator private configuration is present.\n# Production secrets are supplied separately by the operator.\nimport Config\n'
FIXTURE_TEMP="$WORK_ROOT/prod.secret.exs.fixture"
printf '%s' "$FIXTURE_CONTENT" >"$FIXTURE_TEMP"
[[ $(hash_file "$FIXTURE_TEMP") == "$QA_CONFIG_FIXTURE_SHA256" ]] || fail 65 'build fixture bytes do not match the approved no-key fixture'
if [[ -e $CONFIG_SECRET || -L $CONFIG_SECRET ]]; then
    [[ -f $CONFIG_SECRET && $(hash_file "$CONFIG_SECRET") == "$QA_CONFIG_FIXTURE_SHA256" ]] || \
        fail 65 'refusing to compile with an unclassified private production config'
else
    cp -- "$FIXTURE_TEMP" "$CONFIG_SECRET"
    FIXTURE_CREATED=1
fi

cleanup_fixture() {
    local result=$?
    trap - EXIT
    if [[ $FIXTURE_CREATED == 1 ]]; then
        if [[ -f $CONFIG_SECRET && $(hash_file "$CONFIG_SECRET") == "$QA_CONFIG_FIXTURE_SHA256" ]]; then
            rm -- "$CONFIG_SECRET"
        else
            printf 'build-only fixture changed unexpectedly; preserved at %s\n' "$CONFIG_SECRET" >&2
            result=1
        fi
    fi
    exit "$result"
}
trap cleanup_fixture EXIT

if [[ -n ${UNFATHOMABLY_SYSLOG_SOURCE_DIR:-} ]]; then
    previous_driver="$UNFATHOMABLY_SYSLOG_SOURCE_DIR/priv/syslog_drv.so"
    if [[ -e $previous_driver || -L $previous_driver ]]; then
        [[ -f $previous_driver && ! -L $previous_driver ]] || fail 65 'syslog driver input is not a regular file'
        [[ $(hash_file "$previous_driver") == "$QA_SYSLOG_DRIVER_SHA256" ]] || \
            fail 65 'syslog source contains an unclassified prebuilt driver'
        preserved_driver="$WORK_ROOT/evidence/qa-only-syslog_drv.so"
        [[ ! -e $preserved_driver && ! -L $preserved_driver ]] || fail 73 'QA driver evidence path already exists'
        mkdir -p -- "$(dirname -- "$preserved_driver")"
        mv -- "$previous_driver" "$preserved_driver"
        printf 'preserved_qa_only_syslog_driver_sha256=%s\n' "$QA_SYSLOG_DRIVER_SHA256"
    fi
fi

previous_build_driver="$MIX_BUILD_PATH/lib/syslog/priv/syslog_drv.so"
if [[ -e $previous_build_driver || -L $previous_build_driver ]]; then
    [[ -f $previous_build_driver && ! -L $previous_build_driver ]] || \
        fail 65 'existing Mix output syslog driver is not a regular file'
    previous_build_driver_hash="$(hash_file "$previous_build_driver")"
    preserved_build_driver="$WORK_ROOT/evidence/preexisting-syslog_drv.so"
    [[ ! -e $preserved_build_driver && ! -L $preserved_build_driver ]] || \
        fail 73 'preexisting syslog driver evidence path already exists'
    mkdir -p -- "$(dirname -- "$preserved_build_driver")"
    mv -- "$previous_build_driver" "$preserved_build_driver"
    printf 'preserved_preexisting_syslog_driver_sha256=%s\n' "$previous_build_driver_hash"
fi

cd -- "$PROJECT_ROOT"
printf 'release_build_id=%s\nproject_source_sha256_mix_exs=%s\nproject_source_sha256_mix_lock=%s\n' \
    "$RUN_ID" "$MIX_EXS_BEFORE" "$MIX_LOCK_BEFORE"
printf 'pc_version=%s\npc_archive_sha256=%s\npc_contents_sha256=%s\n' \
    "$PC_VERSION" "$PC_ARCHIVE_SHA256" "$PC_CONTENTS_SHA256"

MIX_REBAR3="$REBAR_WRAPPER" mix deps.get --check-locked
if [[ -z ${UNFATHOMABLY_SYSLOG_SOURCE_DIR:-} ]]; then
    UNFATHOMABLY_SYSLOG_SOURCE_DIR="$MIX_DEPS_PATH/syslog"
    export UNFATHOMABLY_SYSLOG_SOURCE_DIR
fi
[[ -d $UNFATHOMABLY_SYSLOG_SOURCE_DIR ]] || fail 66 'syslog dependency source is missing after locked dependency resolution'
MIX_REBAR3="$REBAR_WRAPPER" mix deps.compile syslog --force
compiled_driver="$MIX_BUILD_PATH/lib/syslog/priv/syslog_drv.so"
[[ -f $compiled_driver && ! -L $compiled_driver ]] || fail 65 'native provider did not create the syslog driver'
COMPILED_DRIVER_SHA256="$(hash_file "$compiled_driver")"
printf 'fresh_syslog_driver_sha256=%s\n' "$COMPILED_DRIVER_SHA256"
MIX_REBAR3="$REBAR_WRAPPER" mix compile --force --warnings-as-errors --no-all-warnings
UNFATHOMABLY_EXPECTED_DRIVER_SHA256="$COMPILED_DRIVER_SHA256" \
    MIX_REBAR3="$REBAR_WRAPPER" mix run --no-start --no-compile --no-deps-check \
    build_scripts/unfathomably-native-driver-check.exs "$compiled_driver"
MIX_REBAR3="$REBAR_WRAPPER" mix run --no-start --no-compile --no-deps-check \
    build_scripts/unfathomably-runtime-check.exs
MIX_REBAR3="$REBAR_WRAPPER" mix release --path "$RELEASE_PATH"

legacy_changelog="$RELEASE_PATH/share/changelogs/changelog.txt"
legacy_changelog_tmp="$legacy_changelog.tmp.$$"
mkdir -p -- "$(dirname -- "$legacy_changelog")"
# Published builds use their matching notes. A development version without
# a dated entry still derives the legacy changelog from Unreleased.
release_version="$(awk -F'"' '/version: version\("[0-9]/{ print $2; exit }' "$PROJECT_ROOT/mix.exs")"
[[ $release_version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail 66 'cannot determine the release changelog version'
if ! awk -v version="$release_version" '
    { sub(/\r$/, "") }
    /^## / {
        heading = $0
        sub(/^## \[/, "", heading)
        sub(/\].*$/, "", heading)
        section = heading == version ? "release" : heading == "Unreleased" ? "unreleased" : ""
        if (section == "release") found_release = 1
        next
    }
    section != "" {
        notes[section] = notes[section] $0 "\n"
        if ($0 ~ /[^[:space:]]/) has_content[section] = 1
    }
    END {
        selected = found_release ? "release" : "unreleased"
        if (!has_content[selected]) exit 1
        printf "%s", notes[selected]
    }
' "$CHANGELOG_ROOT/CHANGELOG.md" > "$legacy_changelog_tmp"; then
    rm -f -- "$legacy_changelog_tmp"
    fail 66 'canonical changelog has no notes for this release'
fi
mv -- "$legacy_changelog_tmp" "$legacy_changelog"

for changelog in CHANGELOG.md CHANGELOG_soapbox.md; do
    source_file="$CHANGELOG_ROOT/$changelog"
    [[ -f $source_file ]] || continue
    destination="$RELEASE_PATH/share/changelogs/$changelog"
    mkdir -p -- "$(dirname -- "$destination")"
    if [[ -e $destination || -L $destination ]]; then
        cmp -s -- "$source_file" "$destination" || fail 65 "release changelog conflicts with source: $changelog"
    else
        cp -p -- "$source_file" "$destination"
    fi
    [[ $(hash_file "$source_file") == "$(hash_file "$destination")" ]] || fail 65 "release changelog changed while packaging: $changelog"
done

find "$RELEASE_PATH/lib" -type f -path '*/priv/static/*' -print -quit | grep -q . || \
    fail 65 'release contains no application static assets'
driver_count="$(find "$RELEASE_PATH/lib" -type f -name syslog_drv.so -print | wc -l | tr -d '[:space:]')"
[[ $driver_count == 1 ]] || fail 65 "expected one freshly built syslog driver, found $driver_count"
release_driver="$(find "$RELEASE_PATH/lib" -type f -name syslog_drv.so -print -quit)"
[[ $(hash_file "$release_driver") == "$COMPILED_DRIVER_SHA256" ]] || \
    fail 65 'packaged syslog driver differs from the driver that passed load/unload'
if find "$RELEASE_PATH" -type f -name prod.secret.exs -print -quit | grep -q .; then
    fail 65 'release contains a production secret file'
fi
if grep -R -I -F -q 'Build-only QA placeholder; no operator private configuration is present.' "$RELEASE_PATH"; then
    fail 65 'release contains the build-only config fixture'
fi

[[ $(hash_file "$PROJECT_ROOT/mix.exs") == "$MIX_EXS_BEFORE" ]] || fail 65 'mix.exs changed during release build'
[[ $(hash_file "$PROJECT_ROOT/mix.lock") == "$MIX_LOCK_BEFORE" ]] || fail 65 'mix.lock changed during release build'
[[ $(hash_file "$PROJECT_ROOT/build_scripts/unfathomably-runtime-check.exs") == "$RUNTIME_CHECK_BEFORE" ]] || \
    fail 65 'runtime check source changed during release build'
[[ $(hash_file "$PROJECT_ROOT/build_scripts/unfathomably-native-driver-check.exs") == "$DRIVER_CHECK_BEFORE" ]] || \
    fail 65 'native driver check source changed during release build'
[[ $(hash_file "$PROJECT_ROOT/installation/pleroma.nginx") == "$NGINX_CONFIG_BEFORE" ]] || \
    fail 65 'release nginx configuration changed during release build'

{
    printf 'schema\t1\n'
    printf 'mix_exs_sha256\t%s\n' "$MIX_EXS_BEFORE"
    printf 'mix_lock_sha256\t%s\n' "$MIX_LOCK_BEFORE"
    printf 'runtime_check_sha256\t%s\n' "$RUNTIME_CHECK_BEFORE"
    printf 'native_driver_check_sha256\t%s\n' "$DRIVER_CHECK_BEFORE"
    printf 'nginx_config_sha256\t%s\n' "$NGINX_CONFIG_BEFORE"
    printf 'syslog_driver_sha256\t%s\n' "$COMPILED_DRIVER_SHA256"
    printf 'pc_archive_sha256\t%s\n' "$PC_ARCHIVE_SHA256"
    printf 'pc_contents_sha256\t%s\n' "$PC_CONTENTS_SHA256"
    printf 'release_tree\t%s\n' "$(basename -- "$RELEASE_PATH")"
    (
        cd -- "$RELEASE_PATH"
        find . -mindepth 1 -print0 | LC_ALL=C sort -z | while IFS= read -r -d '' entry; do
            relative="${entry#./}"
            [[ $relative != *$'\n'* && $relative != *$'\t'* ]] || exit 65
            mode="$(stat -c '%a' -- "$entry")"
            if [[ -L $entry ]]; then
                target="$(readlink -- "$entry")"
                [[ $target != *$'\n'* && $target != *$'\t'* ]] || exit 65
                printf 'link\t%s\t%s\t%s\n' "$relative" "$mode" "$target"
            elif [[ -d $entry ]]; then
                printf 'dir\t%s\t%s\n' "$relative" "$mode"
            elif [[ -f $entry ]]; then
                bytes="$(stat -c '%s' -- "$entry")"
                file_hash="$(sha256sum -- "$entry" | cut -d ' ' -f 1)"
                printf 'file\t%s\t%s\t%s\t%s\n' "$relative" "$mode" "$bytes" "$file_hash"
            else
                printf 'unsupported package entry: %s\n' "$relative" >&2
                exit 65
            fi
        done
    )
} >"$MANIFEST_PATH"

tar --version | grep -q 'GNU tar' || fail 69 'GNU tar is required for the immutable package archive'
tar --sort=name --mtime='@0' --owner=0 --group=0 --numeric-owner --format=posix \
    --pax-option=delete=atime,delete=ctime \
    -cf - -C "$RELEASE_PATH" . | gzip -n >"$PACKAGE_PATH"
# Keep the checksum portable when the GitLab artifact is downloaded elsewhere.
printf '%s  %s\n' "$(hash_file "$PACKAGE_PATH")" "$(basename -- "$PACKAGE_PATH")" >"$PACKAGE_HASH_PATH"

printf 'release_path=%s\npackage_path=%s\npackage_sha256=%s\nmanifest_path=%s\n' \
    "$RELEASE_PATH" "$PACKAGE_PATH" "$(hash_file "$PACKAGE_PATH")" "$MANIFEST_PATH"

# end of unfathomably-release-build.sh
