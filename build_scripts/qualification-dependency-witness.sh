#!/usr/bin/env bash
# Project: Unfathomably private dependency qualification
# File: qualification-dependency-witness.sh
# Purpose: Reuse only unchanged, successfully compiled private dependencies.
# Responsibilities: Bounded content identities, atomic witnesses and invalidation.
# Does not certify tests, fetch dependencies, bypass strict compilation or deploy.

set -Eeuo pipefail
umask 077
[[ ${BASH_VERSINFO[0]} -ge 5 ]]
fail() { printf 'dependency witness refused: %s\n' "$1" >&2; exit 2; }
miss() { printf 'dependency witness miss: %s\n' "$1" >&2; exit 10; }

[[ $# == 2 || $# == 3 ]] || fail 'argument count'
MODE=$1
[[ $MODE == check || $MODE == invalidate || $MODE == seal ]] || fail 'operation'
[[ $# == 2 || $MODE == seal ]] || fail 'unexpected fingerprint'
SOURCE=$(realpath -- "$2")
[[ $2 == "$SOURCE" && ! -L $2 && -d $SOURCE ]] || fail 'source root'
[[ ${MIX_ENV:-} == test ]] || fail 'only the private test build is supported'
for name in MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_EXS MIX_TARGET MIX_HOME MIX_ARCHIVES MIX_REBAR3; do
    [[ -z ${!name:-} ]] || fail 'unsupported external build override'
done
BUILD=$SOURCE/_build/test
[[ -d $BUILD && ! -L $SOURCE/_build && ! -L $BUILD && ! -L $BUILD/lib ]] || fail 'build root'
WITNESS=$BUILD/.qualification-dependencies.tsv
[[ ! -L $WITNESS && ! -L $BUILD/.qualification-dependencies.lock ]] || fail 'witness indirection'
exec 8>"$BUILD/.qualification-dependencies.lock"
flock -n 8 || fail 'another dependency operation is active'

if [[ $MODE == invalidate ]]; then
    [[ ! -e $WITNESS || -f $WITNESS ]] || fail 'witness type'
    rm -f -- "$WITNESS"
    exit 0
fi

EXPECTED=${3:-}
[[ -z $EXPECTED || $EXPECTED =~ ^[a-f0-9]{64}$ ]] || fail 'expected fingerprint'
if [[ $MODE == check ]]; then
    [[ -f $WITNESS ]] || miss 'absent'
    [[ $(stat -c %s -- "$WITNESS") -le 1024 && $(wc -l <"$WITNESS") == 7 ]] || miss 'incomplete or oversized'
    mapfile -t SAVED <"$WITNESS"
    [[ ${#SAVED[@]} == 7 && ${SAVED[0]} == $'schema\t1' ]] || miss 'schema'
    [[ ${SAVED[1]} =~ ^created$'\t'([1-9][0-9]{9})$ ]] || miss 'creation time'
    CREATED=${BASH_REMATCH[1]}
    NOW=$(date +%s)
    # A fresh full dependency check is mandatory at least once per day.
    [[ $CREATED -le $NOW && $((NOW - CREATED)) -le 86400 ]] || miss 'expired or future witness'
    fields=(inputs artifacts tools environment fingerprint)
    for i in 0 1 2 3 4; do
        [[ ${SAVED[$((i + 2))]} == "${fields[$i]}"$'\t'* ]] || miss 'field order'
        value=${SAVED[$((i + 2))]#*$'\t'}
        [[ $value =~ ^[a-f0-9]{64}$ ]] || miss 'fingerprint encoding'
    done
fi

WORK=$(mktemp -d "$BUILD/.qualification-dependencies-XXXXXXXX")
cleanup() {
    [[ $WORK == "$BUILD/".qualification-dependencies-* && ! -L $WORK ]] || return 2
    rm -f -- "$WORK/entries" "$WORK/input.meta" "$WORK/input.files" "$WORK/artifact.meta" "$WORK/artifact.files" \
        "$WORK/tool.meta" "$WORK/tool.files" "$WORK/sorted.meta" "$WORK/contents" "$WORK/probe" "$WORK/new-witness"
    rmdir -- "$WORK"
}
trap cleanup EXIT
for group in input artifact tool; do : >"$WORK/$group.meta"; : >"$WORK/$group.files"; done
TOTAL_FILES=0
TOTAL_BYTES=0
ELIXIR_LIB=
OTP_LIB=
ERTS_BIN=
MIX_TOOL_HOME=${HOME:?}/.mix

# Do not follow directory links. Dependency build links must resolve into trees
# also fingerprinted here; otherwise a hidden external change could evade reuse.
collect_tree() {
    local root=$1 group=$2 prune=$3 entry kind mode size target resolved
    [[ -d $root && ! -L $root ]] || fail 'missing or redirected input tree'
    local args=("$root")
    if [[ $prune == app ]]; then args+=(-path "$root/pleroma" -prune -o); fi
    find "${args[@]}" -printf '%p\0%y\0%m\0%s\0%l\0' | head -c 16777217 >"$WORK/entries"
    [[ $(stat -c %s -- "$WORK/entries") -le 16777216 ]] || fail 'tree inventory exceeds 16 MiB'
    while IFS= read -r -d '' entry && IFS= read -r -d '' kind && IFS= read -r -d '' mode &&
        IFS= read -r -d '' size && IFS= read -r -d '' target; do
        [[ $entry != *$'\n'* && $entry != *$'\r'* && $entry != *$'\t'* &&
            $target != *$'\n'* && $target != *$'\r'* && $target != *$'\t'* ]] || fail 'control character in an input path'
        TOTAL_FILES=$((TOTAL_FILES + 1))
        [[ $TOTAL_FILES -le 50000 ]] || fail 'input inventory exceeds 50000 entries'
        printf '%s\t%s\t%s\t%s\n' "$entry" "$kind" "$mode" "$target" >>"$WORK/$group.meta"
        case $kind in
            d) ;;
            f)
                [[ $size =~ ^[0-9]+$ ]] || fail 'input size'
                TOTAL_BYTES=$((TOTAL_BYTES + size))
                [[ $TOTAL_BYTES -le 1073741824 ]] || fail 'input bytes exceed 1 GiB'
                printf '%s\0' "$entry" >>"$WORK/$group.files"
                ;;
            l)
                resolved=$(realpath -e -- "$entry") || fail 'dangling input link'
                if [[ $group == tool ]]; then
                    [[ $resolved == "$ELIXIR_LIB/"* || $resolved == "$OTP_LIB/"* || $resolved == "$ERTS_BIN/"* || $resolved == "$MIX_TOOL_HOME/"* ]] || fail 'external tool-tree link'
                else
                    case $resolved in
                        "$SOURCE/deps/"*|"$SOURCE/vendor/"*|"$SOURCE/config/"*) ;;
                        "$BUILD/lib/pleroma"|"$BUILD/lib/pleroma/"*) fail 'dependency link reaches the application build' ;;
                        "$BUILD/lib/"*) ;;
                        *) fail 'external dependency link' ;;
                    esac
                fi
                printf '%s\tresolved\t%s\n' "$entry" "$resolved" >>"$WORK/$group.meta"
                ;;
            *) fail 'nonregular input' ;;
        esac
    done <"$WORK/entries"
}

collect_file() {
    local file=$1 group=$2 resolved size
    resolved=$(realpath -e -- "$file") || fail 'missing input file'
    [[ -f $resolved ]] || fail 'input file type'
    size=$(stat -c %s -- "$resolved")
    TOTAL_BYTES=$((TOTAL_BYTES + size))
    TOTAL_FILES=$((TOTAL_FILES + 1))
    [[ $TOTAL_BYTES -le 1073741824 && $TOTAL_FILES -le 50000 ]] || fail 'input resource bound'
    printf '%s\tfile\t%s\t%s\n' "$file" "$(stat -c %a -- "$resolved")" "$resolved" >>"$WORK/$group.meta"
    printf '%s\0' "$resolved" >>"$WORK/$group.files"
}

digest_group() {
    local group=$1 result
    LC_ALL=C sort -- "$WORK/$group.meta" >"$WORK/sorted.meta"
    LC_ALL=C sort -z -- "$WORK/$group.files" | xargs -0 -r sha256sum --zero -- >"$WORK/contents"
    result=$(cat -- "$WORK/sorted.meta" "$WORK/contents" | sha256sum)
    printf '%s' "${result%% *}"
}

for file in mix.exs mix.lock .tool-versions build_scripts/qualification-private.sh; do
    [[ -f $SOURCE/$file && ! -L $SOURCE/$file ]] || fail 'missing or redirected project input'
    collect_file "$SOURCE/$file" input
done
collect_file "$(realpath -- "$0")" input
for dir in config deps vendor; do collect_tree "$SOURCE/$dir" input none; done
collect_tree "$BUILD/lib" artifact app
[[ -s $WORK/artifact.files ]] || fail 'no compiled dependency artifacts'
INPUTS=$(digest_group input)
ARTIFACTS=$(digest_group artifact)

# Probe the selected VM, not just an asdf shim or the text in .tool-versions.
# Loading Mix's application metadata does not start Pleroma, a repo or a server.
elixir -e 'Application.load(:mix); IO.puts("schema=1"); IO.puts("elixir=" <> System.version()); IO.puts("mix=" <> to_string(Application.spec(:mix, :vsn))); IO.puts("otp=" <> to_string(:erlang.system_info(:otp_release))); IO.puts("erts=" <> to_string(:erlang.system_info(:version))); IO.puts("elixir_lib=" <> Path.dirname(to_string(:code.lib_dir(:elixir)))); IO.puts("otp_root=" <> to_string(:code.root_dir())); IO.puts("erts_bin=" <> Path.join([to_string(:code.root_dir()), "erts-" <> to_string(:erlang.system_info(:version)), "bin"]))' \
    2>&1 | head -c 16385 >"$WORK/probe"
[[ $(stat -c %s -- "$WORK/probe") -le 16384 && $(wc -l <"$WORK/probe") == 8 ]] || fail 'tool probe encoding'
mapfile -t PROBE <"$WORK/probe"
[[ ${PROBE[0]} == schema=1 && ${PROBE[1]} == elixir=* && ${PROBE[2]} == mix=* &&
    ${PROBE[3]} == otp=* && ${PROBE[4]} == erts=* && ${PROBE[5]} == elixir_lib=* &&
    ${PROBE[6]} == otp_root=* && ${PROBE[7]} == erts_bin=* ]] || fail 'tool probe fields'
ELIXIR_LIB=$(realpath -e -- "${PROBE[5]#*=}")
OTP_ROOT=$(realpath -e -- "${PROBE[6]#*=}")
OTP_LIB=$OTP_ROOT/lib
ERTS_BIN=$(realpath -e -- "${PROBE[7]#*=}")
[[ -d $ELIXIR_LIB/elixir/ebin && -d $ELIXIR_LIB/mix/ebin && $ERTS_BIN == "$OTP_ROOT/"* ]] || fail 'selected compiler layout'
printf '%s\tprobe\t%s\n' "$SOURCE" "$(sha256sum "$WORK/probe" | cut -d ' ' -f 1)" >>"$WORK/tool.meta"
for name in mix elixir erl asdf make cc gcc c++ ar ld pkg-config bash; do
    if tool=$(command -v "$name"); then collect_file "$tool" tool; fi
done
# The asdf shims are not the selected launchers. Bind both, together with the
# default Mix archives and rebar tools that the real Mix CLI can load.
for launcher in "$ELIXIR_LIB/../bin/mix" "$ELIXIR_LIB/../bin/elixir" "$OTP_ROOT/bin/erl"; do
    collect_file "$launcher" tool
done
if [[ -e $MIX_TOOL_HOME || -L $MIX_TOOL_HOME ]]; then
    collect_tree "$MIX_TOOL_HOME" tool none
else
    printf '%s\tabsent\n' "$MIX_TOOL_HOME" >>"$WORK/tool.meta"
fi
collect_tree "$ELIXIR_LIB" tool none
if [[ $OTP_LIB != "$ELIXIR_LIB" ]]; then collect_tree "$OTP_LIB" tool none; fi
collect_tree "$ERTS_BIN" tool none
TOOLS=$(digest_group tool)

# Only transport and qualification-result identities are transient. Unknown
# environment variables remain bound, so custom compiler flags cannot be hidden.
ENVIRONMENT=$(
    while IFS= read -r -d '' item; do
        name=${item%%=*}
        case $name in
            PWD|OLDPWD|SHLVL|_|SSH_CLIENT|SSH_CONNECTION|SSH_TTY|SSH_AUTH_SOCK|SUDO_COMMAND|SUDO_USER|SUDO_UID|SUDO_GID|UNFATHOMABLY_QUALIFICATION_ROOT|UNFATHOMABLY_QUALIFICATION_MARKER|UNFATHOMABLY_QUALIFICATION_REPORT|UNFATHOMABLY_QUALIFICATION_SCOPE|UNFATHOMABLY_QUALIFICATION_SOURCE_DIGEST|UNFATHOMABLY_QUALIFICATION_FILES|UNFATHOMABLY_QUALIFICATION_FORCE_DEPS) ;;
            *) printf '%s\0' "$item" ;;
        esac
    done < <(env -0) | LC_ALL=C sort -z | sha256sum
)
ENVIRONMENT=${ENVIRONMENT%% *}
KEY=$(printf '%s\0' "$SOURCE" "$INPUTS" "$ARTIFACTS" "$TOOLS" "$ENVIRONMENT" | sha256sum)
KEY=${KEY%% *}

if [[ $MODE == check ]]; then
    values=("$INPUTS" "$ARTIFACTS" "$TOOLS" "$ENVIRONMENT" "$KEY")
    for i in 0 1 2 3 4; do
        [[ ${SAVED[$((i + 2))]} == "${fields[$i]}"$'\t'"${values[$i]}" ]] || miss "${fields[$i]} changed"
    done
    printf '%s\n' "$KEY"
else
    [[ -z $EXPECTED || $EXPECTED == "$KEY" ]] || fail 'inputs or artifacts changed during the reused compile'
    printf 'schema\t1\ncreated\t%s\ninputs\t%s\nartifacts\t%s\ntools\t%s\nenvironment\t%s\nfingerprint\t%s\n' \
        "$(date +%s)" "$INPUTS" "$ARTIFACTS" "$TOOLS" "$ENVIRONMENT" "$KEY" >"$WORK/new-witness"
    mv -f -- "$WORK/new-witness" "$WITNESS"
    printf '%s\n' "$KEY"
fi

# end of qualification-dependency-witness.sh
