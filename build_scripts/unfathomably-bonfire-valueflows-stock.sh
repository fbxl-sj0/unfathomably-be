#!/usr/bin/env bash

#
# Project: Unfathomably federation smoke tests
# File: unfathomably-bonfire-valueflows-stock.sh
# Purpose: Qualify a digest-pinned published Bonfire Coordination image.
# Responsibilities: Prove signed federation, native state, and browser workflows.
# The fixture uses the published peer, normal sender, and an isolated TLS bridge.
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FAMILY_HARNESS="$SCRIPT_DIR/unfathomably-gotosocial-smoke.sh"
NATIVE_BROWSER_HELPER="$SCRIPT_DIR/unfathomably-native-workflow-browser.sh"
COORDINATION_BROWSER_DRIVER="$SCRIPT_DIR/unfathomably-coordination-workflow-browser.cjs"

if [ ! -f "$FAMILY_HARNESS" ] || [ ! -f "$NATIVE_BROWSER_HELPER" ] || \
   [ ! -f "$COORDINATION_BROWSER_DRIVER" ]; then
    printf 'Required account-federation harness or browser driver is missing\n' >&2
    exit 1
fi

export SMOKE_PREFIX="${SMOKE_PREFIX:-unfathomably-bonfire-valueflows-smoke}"
export BE_HOST="${BE_HOST:-unfathomably-bonfire-valueflows.example.com}"
export BE_PORT="${BE_PORT:-5101}"
export BE_DB_NAME="${BE_DB_NAME:-unfathomably_bonfire_valueflows_smoke_be}"
export GTS_HOST="${GTS_HOST:-bonfire-valueflows-ref.example.com}"
export GTS_PORT="${GTS_PORT:-5102}"
export GTS_APP_PORT=4000
export GTS_FORWARDED_PROTO=https
export GTS_LABEL="Bonfire ValueFlows"
export GTS_USERNAME=coordinator
export SMOKE_TLS=1
export SMOKE_INTERNAL_NETWORK=1
# Both peers run on the internal bridge. The smoke image ships Hex and Rebar
# in root's Mix home. Reuse that tooling and the prepared dependency cache.
export SMOKE_OFFLINE_DEPS=1
export SMOKE_MIX_HOME="${SMOKE_MIX_HOME:-/root/.mix}"
export BE_FEDERATION_SCHEME=https
export BE_FEDERATION_PORT=443

# shellcheck source-path=SCRIPTDIR
# shellcheck source=unfathomably-gotosocial-smoke.sh
source "$FAMILY_HARNESS"

# Only the disposable BE process and its in-container probe use this cookie.
SMOKE_BE_COOKIE="$(openssl rand -hex 32)"
SMOKE_BE_ERL_OPTIONS="-sname matrix_be -setcookie $SMOKE_BE_COOKIE"

# shellcheck source=unfathomably-native-workflow-browser.sh
source "$NATIVE_BROWSER_HELPER"

BONFIRE_IMAGE="${BONFIRE_IMAGE:-docker.io/bonfirenetworks/bonfire@sha256:6bd053309e3eb1b0f28af17bd69abf5044030abd67353a1d1ff50e26f035565d}"
BONFIRE_IMAGE_ID="${BONFIRE_IMAGE_ID:-sha256:aac12f5aa131d48f636bbc28b13a283a18df0a14546806d9df19039df1b4a112}"
BONFIRE_PUBLISHER_SHA256="$(sha256sum "$BE_ROOT/lib/pleroma/web/activity_pub/publisher.ex" | cut -d' ' -f1)"
BONFIRE_REPORT_DIR="${BONFIRE_REPORT_DIR:-$WORK_DIR/bonfire-report}"
BONFIRE_POSTGIS_IMAGE="${BONFIRE_POSTGIS_IMAGE:-postgis/postgis:17-3.5-alpine}"
BONFIRE_PASSWORD="${BONFIRE_PASSWORD:-Bonfire-smoke-password-12345}"
BONFIRE_DB_USER="${BONFIRE_DB_USER:-bonfire}"
BONFIRE_DB_PASSWORD="${BONFIRE_DB_PASSWORD:-bonfire-smoke-postgres-password}"
BONFIRE_DB_NAME="${BONFIRE_DB_NAME:-bonfire}"
BONFIRE_DB_CONTAINER="${PREFIX}-bonfire-db"
BONFIRE_DB_VOLUME="${PREFIX}-bonfire-postgres"
BONFIRE_CA_BUNDLE="$WORK_DIR/bonfire-ca-bundle.crt"
BONFIRE_SECRET_KEY_BASE="bonfire-smoke-secret-key-base-0123456789abcdefghijklmnopqrstuvwxyz"
BONFIRE_SIGNING_SALT="bonfire-smoke-signing-salt-0123456789"
BONFIRE_ENCRYPTION_SALT="bonfire-smoke-encryption-salt-0123456789"
BONFIRE_FE_ROOT="${BONFIRE_FE_ROOT:-${FE_ROOT:-$BE_ROOT/../unfathomably-fe}}"
BONFIRE_FE_CONTAINER="${SMOKE_PREFIX}-fe"
BONFIRE_FE_BUILD_ROOT="$WORK_DIR/unfathomably-fe-build"
BONFIRE_FE_DIST="$WORK_DIR/unfathomably-fe-dist"
BONFIRE_FE_CONFIG="$WORK_DIR/unfathomably-fe-nginx.conf"
BONFIRE_PLAYWRIGHT_VERSION="${BONFIRE_PLAYWRIGHT_VERSION:-1.62.1}"

cleanup_bonfire_valueflows_smoke() {
    local incoming_status="$?"
    local status="${1:-$incoming_status}"

    if [ "$KEEP_CONTAINERS" = "1" ]; then
        printf 'Preserving Bonfire smoke containers and work directory: %s\n' "$WORK_DIR" >&2
        trap - EXIT
        exit "$status"
    fi

    docker rm -f -v \
        "$BONFIRE_FE_CONTAINER" \
        "$GTS_PROXY_CONTAINER" \
        "$GTS_CONTAINER" \
        "$BONFIRE_DB_CONTAINER" >/dev/null 2>&1 || true
    docker volume rm "$BONFIRE_DB_VOLUME" >/dev/null 2>&1 || true
    cleanup "$status"
}

trap cleanup_bonfire_valueflows_smoke EXIT

prepare_bonfire_image() {
    [[ "$BONFIRE_IMAGE" =~ ^docker\.io/bonfirenetworks/bonfire@sha256:[0-9a-f]{64}$ ]] ||
        fail "Bonfire image must be an official digest-pinned reference"
    [[ "$BONFIRE_IMAGE_ID" =~ ^sha256:[0-9a-f]{64}$ ]] ||
        fail "Bonfire image config digest is missing or invalid"
    [[ "$BONFIRE_PUBLISHER_SHA256" =~ ^[0-9a-f]{64}$ ]] ||
        fail "The canonical publisher source hash is missing or invalid"

    local image_details
    image_details="$(docker image inspect --format '{{.Id}} {{.Os}} {{.Architecture}}' "$BONFIRE_IMAGE")"
    [ "$image_details" = "$BONFIRE_IMAGE_ID linux amd64" ] ||
        fail "Published Coordination image identity or architecture mismatch"
    printf '%s\n' "BONFIRE_STOCK_IMAGE=$BONFIRE_IMAGE $image_details"
}

prepare_bonfire_ca_bundle() {
    docker run --rm --entrypoint /bin/sh "$BONFIRE_IMAGE" \
        -c 'cat /etc/ssl/certs/ca-certificates.crt' >"$BONFIRE_CA_BUNDLE"
    cat "$SMOKE_CA_CERT" >>"$BONFIRE_CA_BUNDLE"
}

bonfire_environment() {
    printf '%s\n' \
        -e "DATABASE_URL=ecto://$BONFIRE_DB_USER:$BONFIRE_DB_PASSWORD@$BONFIRE_DB_CONTAINER/$BONFIRE_DB_NAME" \
        -e "POSTGRES_HOST=$BONFIRE_DB_CONTAINER" \
        -e "POSTGRES_USER=$BONFIRE_DB_USER" \
        -e "POSTGRES_DB=$BONFIRE_DB_NAME" \
        -e "POSTGRES_PASSWORD=$BONFIRE_DB_PASSWORD" \
        -e "HOSTNAME=$GTS_HOST" \
        -e SERVER_PORT=4000 \
        -e PUBLIC_PORT=443 \
        -e FEDERATE=yes \
        -e DB_MIGRATE_INDEXES_CONCURRENTLY=false \
        -e PROD_LOG_LEVEL=info \
        -e "SSRF_ALLOW_HOSTS=$BE_HOST:443,$GTS_HOST:443" \
        -e PHX_SERVER=yes \
        -e "SECRET_KEY_BASE=$BONFIRE_SECRET_KEY_BASE" \
        -e "SIGNING_SALT=$BONFIRE_SIGNING_SALT" \
        -e "ENCRYPTION_SALT=$BONFIRE_ENCRYPTION_SALT" \
        -e SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt
}

start_bonfire_valueflows() {
    local -a environment

    mapfile -t environment < <(bonfire_environment)

    docker volume create "$BONFIRE_DB_VOLUME" >/dev/null
    docker run -d \
        --name "$BONFIRE_DB_CONTAINER" \
        --hostname "$BONFIRE_DB_CONTAINER" \
        --network "$NETWORK" \
        --network-alias "$BONFIRE_DB_CONTAINER" \
        -e POSTGRES_USER="$BONFIRE_DB_USER" \
        -e POSTGRES_PASSWORD="$BONFIRE_DB_PASSWORD" \
        -e POSTGRES_DB="$BONFIRE_DB_NAME" \
        -v "$BONFIRE_DB_VOLUME:/var/lib/postgresql/data" \
        "$BONFIRE_POSTGIS_IMAGE" >/dev/null

    for _ in $(seq 1 120); do
        if docker exec "$BONFIRE_DB_CONTAINER" \
            pg_isready -U "$BONFIRE_DB_USER" -d "$BONFIRE_DB_NAME" >/dev/null 2>&1; then
            break
        fi
        sleep 1
    done

    docker exec "$BONFIRE_DB_CONTAINER" \
        pg_isready -U "$BONFIRE_DB_USER" -d "$BONFIRE_DB_NAME" >/dev/null 2>&1 || \
        fail "Bonfire PostGIS did not become ready"

    #
    # Bonfire's release contains a single named release executable.  Its
    # startup path runs EctoSparkles.AutoMigrator before the endpoint accepts
    # traffic, so there is no separate generic migrate or server executable.
    #
    docker run -d \
        --name "$GTS_CONTAINER" \
        --hostname "$GTS_APP_HOST" \
        --network "$NETWORK" \
        --network-alias "$GTS_APP_HOST" \
        "${environment[@]}" \
        -v "$BONFIRE_CA_BUNDLE:/etc/ssl/certs/ca-certificates.crt:ro" \
        "$BONFIRE_IMAGE" ./bin/bonfire start >/dev/null

    start_gts_proxy
}

wait_bonfire_valueflows() {
    for _ in $(seq 1 300); do
        if curl -fsS "$GTS_BASE/" >/dev/null 2>&1; then
            return 0
        fi
        sleep 1
    done

    docker logs "$GTS_CONTAINER" >&2 || true
    docker logs "$BONFIRE_DB_CONTAINER" >&2 || true
    fail "Timed out waiting for Bonfire ValueFlows at $GTS_BASE"
}

bonfire_rpc() {
    local code="$1"

    timeout --kill-after=10s 120s docker exec "$GTS_CONTAINER" ./bin/bonfire rpc "$code"
}

bonfire_rpc_value() {
    local code="$1"

    #
    # The stock release may write emulator and application diagnostics to
    # standard output before or after the value printed by the RPC expression.
    # Select complete machine-readable result lines instead of assuming that
    # the last physical line belongs to the expression.
    #
    bonfire_rpc "$code" | python3 -c '
import json
import sys

values = []

for raw_line in sys.stdin:
    line = raw_line.strip()

    if line in ("true", "false"):
        values.append(line)
        continue

    try:
        json.loads(line)
    except (TypeError, ValueError):
        continue

    values.append(line)

if not values:
    raise SystemExit("Bonfire RPC did not emit a JSON or boolean result")

print(values[-1])
'
}

bonfire_create_user() {
    local code

    code="
case Bonfire.Me.make_account_and_user(
       \"$GTS_USERNAME\",
       \"$GTS_USERNAME@$GTS_HOST\",
       \"$BONFIRE_PASSWORD\",
       skip_invite_check: true,
       must_confirm?: false
     ) do
  {:ok, user} ->
    IO.puts(Jason.encode!(%{
      id: user.id,
      username: \"$GTS_USERNAME\",
      canonical_url: Bonfire.Common.URIs.canonical_url(user, preload_if_needed: false)
    }))

  other ->
    raise \"Could not create Bonfire user: #{inspect(other)}\"
end
"

    bonfire_rpc_value "$code"
}

bonfire_create_economic_event() {
    local note="$1"
    local create_code inspect_code result

    create_code="
user = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\")

#
# A cold release can let the failed serializer terminate this RPC after the
# native transaction has committed.  The shell verifies committed application
# state in a separate RPC and retries only when no event was retained.
#
_valueflows_schema_loaded = Code.ensure_loaded?(Bonfire.ValueFlows.API.Schema)

attrs = %{
  action: \"produce\",
  agreed_in: \"https://resources.invalid/valueflows-smoke-agreement\",
  has_point_in_time: DateTime.utc_now(),
  is_public: true,
  note: \"$note\",
  resource_name: \"ValueFlows smoke resource\"
}

case ValueFlows.EconomicEvent.EconomicEvents.create(user, attrs) do
  {:ok, %{economic_event: _event}} -> :ok
  other -> raise \"Could not create native EconomicEvent: #{inspect(other)}\"
end
"

    inspect_code="
import Ecto.Query

event_ids =
  Bonfire.Common.Repo.all(
    from event in ValueFlows.EconomicEvent,
      where: event.note == \"$note\" and is_nil(event.deleted_at),
      select: event.id
  )

case event_ids do
  [event_id] ->
    {:ok, event} = ValueFlows.EconomicEvent.EconomicEvents.one(id: event_id)
    configured_root_schema = Application.get_env(:bonfire, :graphql_schema_module)

    IO.puts(Jason.encode!(%{
      action: event.action_id,
      agreed_in: event.agreed_in,
      canonical_url: Bonfire.Common.URIs.canonical_url(event, preload_if_needed: true),
      configured_root_schema: inspect(configured_root_schema),
      event_id: event.id,
      has_point_in_time: DateTime.to_iso8601(event.has_point_in_time),
      note: event.note,
      root_schema_loaded:
        is_atom(configured_root_schema) and Code.ensure_loaded?(configured_root_schema),
      valueflows_schema_loaded: Code.ensure_loaded?(Bonfire.ValueFlows.API.Schema)
    }))

  [] ->
    IO.puts(Jason.encode!(%{event_id: nil}))

  ids ->
    raise \"Native EconomicEvent creation duplicated application state: #{inspect(ids)}\"
end
"

    for _attempt in 1 2; do
        bonfire_rpc "$create_code" >/dev/null 2>&1 || true
        result="$(bonfire_rpc_value "$inspect_code")"

        if [ -n "$(json_get_optional "$result" event_id)" ]; then
            printf '%s\n' "$result"
            return 0
        fi
    done

    printf 'Observed native EconomicEvent state: %s\n' "$result" >&2
    fail "Bonfire did not retain its native EconomicEvent creation"
}

bonfire_update_economic_event() {
    local event_id="$1"
    local note="$2"
    local update_code inspect_code result

    update_code="
user = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\")
{:ok, event} = ValueFlows.EconomicEvent.EconomicEvents.one(id: \"$event_id\")

case ValueFlows.EconomicEvent.EconomicEvents.update(user, event, %{note: \"$note\"}) do
  {:ok, _updated} -> :ok
  other -> raise \"Could not update native EconomicEvent: #{inspect(other)}\"
end
"

    inspect_code="
case ValueFlows.EconomicEvent.EconomicEvents.one(id: \"$event_id\") do
  {:ok, event} ->
    configured_root_schema = Application.get_env(:bonfire, :graphql_schema_module)

    IO.puts(Jason.encode!(%{
      event_id: event.id,
      note: event.note,
      root_schema_loaded:
        is_atom(configured_root_schema) and Code.ensure_loaded?(configured_root_schema),
      updated: event.note == \"$note\"
    }))

  _other ->
    IO.puts(Jason.encode!(%{event_id: nil, note: nil, updated: false}))
end
"

    bonfire_rpc "$update_code" >/dev/null 2>&1 || true
    result="$(bonfire_rpc_value "$inspect_code")"
    printf '%s\n' "$result"
}

bonfire_delete_economic_event() {
    local event_id="$1"
    local delete_code inspect_code result

    delete_code="
{:ok, event} = ValueFlows.EconomicEvent.EconomicEvents.one(id: \"$event_id\")

case ValueFlows.EconomicEvent.EconomicEvents.soft_delete(event) do
  {:ok, _deleted} -> :ok
  other -> raise \"Could not delete native EconomicEvent: #{inspect(other)}\"
end
"

    inspect_code="
case Bonfire.Common.Repo.get(ValueFlows.EconomicEvent, \"$event_id\") do
  %{deleted_at: deleted_at} ->
    IO.puts(Jason.encode!(%{
      delete_activity_api_available:
        Code.ensure_loaded?(Bonfire.Social.APActivities) and
          function_exported?(Bonfire.Social.APActivities, :create, 3),
      deleted: not is_nil(deleted_at),
      event_id: \"$event_id\"
    }))

  _other ->
    IO.puts(Jason.encode!(%{
      delete_activity_api_available: false,
      deleted: false,
      event_id: \"$event_id\"
    }))
end
"

    bonfire_rpc "$delete_code" >/dev/null 2>&1 || true
    result="$(bonfire_rpc_value "$inspect_code")"
    printf '%s\n' "$result"
}

bonfire_create_post() {
    local text="$1"
    local reply_to_uri="${2:-}"
    local boundary="${3:-public}"
    local redelivery_count="${4:-0}"
    local code

    [[ "$redelivery_count" =~ ^[0-9]+$ ]] || \
        fail "Bonfire post redelivery count must be a non-negative integer"

    code="
user = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\")

reply_to_id =
  case \"$reply_to_uri\" do
    \"\" ->
      nil

    uri ->
      case Bonfire.Federate.ActivityPub.AdapterUtils.get_or_fetch_and_create_by_uri(uri) do
        {:ok, object} -> object.id
        other -> raise \"Could not resolve reply target: #{inspect(other)}\"
      end
  end

post_attrs = %{
  post_content: %{html_body: \"$text\"},
  reply_to_id: reply_to_id
}

case Bonfire.Posts.publish(
       current_user: user,
       post_attrs: post_attrs,
       boundary: \"$boundary\"
     ) do
  {:ok, post} ->
    activity = Bonfire.Federate.ActivityPub.Outgoing.ap_activity!(post)

    redeliveries =
      case $redelivery_count do
        0 ->
          []

        count ->
          1..count
          |> Task.async_stream(
            fn _attempt -> ActivityPub.Federator.publish(activity) end,
            max_concurrency: count,
            ordered: false,
            timeout: 60_000
          )
          |> Enum.to_list()
      end

    redelivery_ok =
      Enum.all?(redeliveries, fn
        {:ok, {:ok, _job_or_activity}} -> true
        _other -> false
      end)

    IO.puts(Jason.encode!(%{
      id: post.id,
      canonical_url: Bonfire.Common.URIs.canonical_url(post, preload_if_needed: true),
      redeliveries: length(redeliveries),
      redelivery_ok: redelivery_ok
    }))

  other ->
    raise \"Could not create Bonfire post: #{inspect(other)}\"
end
"

    bonfire_rpc_value "$code"
}

bonfire_delete_post() {
    local post_id="$1"
    local code

    code="
user = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\")

case Bonfire.Common.Needles.get(\"$post_id\",
       current_user: user,
       skip_boundary_check: true
     ) do
  {:ok, post} ->
    case Bonfire.Social.Objects.delete(post, current_user: user) do
      {:ok, _deleted} -> IO.puts(Jason.encode!(%{deleted: true, id: \"$post_id\"}))
      other -> raise \"Could not delete Bonfire post: #{inspect(other)}\"
    end

  other ->
    raise \"Could not load Bonfire post for deletion: #{inspect(other)}\"
end
"

    bonfire_rpc_value "$code"
}

bonfire_follow_uri() {
    local uri="$1"
    local code

    code="
user = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\")

case Bonfire.Federate.ActivityPub.AdapterUtils.get_or_fetch_and_create_by_uri(\"$uri\") do
  {:ok, target} ->
    case Bonfire.Social.Graph.Follows.follow(user, target) do
      {:ok, result} -> IO.puts(Jason.encode!(%{ok: true, id: result.id}))
      other -> raise \"Could not follow remote target: #{inspect(other)}\"
    end

  other ->
    raise \"Could not resolve remote follow target: #{inspect(other)}\"
end
"

    bonfire_rpc_value "$code"
}

bonfire_unfollow_uri() {
    local uri="$1"
    local code

    code="
user = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\")

case Bonfire.Federate.ActivityPub.AdapterUtils.get_or_fetch_and_create_by_uri(\"$uri\") do
  {:ok, target} ->
    case Bonfire.Social.Graph.Follows.unfollow(user, target) do
      {:ok, _result} -> IO.puts(Jason.encode!(%{ok: true}))
      other -> raise \"Could not unfollow remote target: #{inspect(other)}\"
    end

  other ->
    raise \"Could not resolve remote unfollow target: #{inspect(other)}\"
end
"

    bonfire_rpc_value "$code"
}

bonfire_like_uri() {
    local uri="$1"
    local code

    code="
user = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\")

case Bonfire.Federate.ActivityPub.AdapterUtils.get_or_fetch_and_create_by_uri(\"$uri\") do
  {:ok, target} ->
    case Bonfire.Social.Likes.like(user, target) do
      {:ok, result} -> IO.puts(Jason.encode!(%{ok: true, id: result.id}))
      other -> raise \"Could not like remote object: #{inspect(other)}\"
    end

  other ->
    raise \"Could not resolve remote like target: #{inspect(other)}\"
end
"

    bonfire_rpc_value "$code"
}

bonfire_unlike_uri() {
    local uri="$1"
    local code

    code="
user = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\")

case Bonfire.Federate.ActivityPub.AdapterUtils.get_or_fetch_and_create_by_uri(\"$uri\") do
  {:ok, target} ->
    case Bonfire.Social.Likes.unlike(user, target) do
      {:ok, _result} -> IO.puts(Jason.encode!(%{ok: true}))
      other -> raise \"Could not unlike remote object: #{inspect(other)}\"
    end

  other ->
    raise \"Could not resolve remote unlike target: #{inspect(other)}\"
end
"

    bonfire_rpc_value "$code"
}

bonfire_flag_uri() {
    local uri="$1"
    local comment="$2"
    local code

    code="
user = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\")

case Bonfire.Federate.ActivityPub.AdapterUtils.get_or_fetch_and_create_by_uri(\"$uri\") do
  {:ok, target} ->
    case Bonfire.Social.Flags.flag(user, target,
           forward: true,
           comment: \"$comment\"
         ) do
      {:ok, result} -> IO.puts(Jason.encode!(%{ok: true, id: result.id}))
      other -> raise \"Could not flag remote object: #{inspect(other)}\"
    end

  other ->
    raise \"Could not resolve remote report target: #{inspect(other)}\"
end
"

    bonfire_rpc_value "$code"
}

bonfire_poll_boolean() {
    local code="$1"
    local expected="$2"
    local message="$3"
    local result=""

    for _ in $(seq 1 90); do
        result="$(bonfire_rpc_value "$code" 2>/dev/null || true)"

        if [ "$result" = "$expected" ]; then
            return 0
        fi

        sleep 2
    done

    printf 'Observed Bonfire RPC value: %s\n' "$result" >&2
    fail "$message"
}

poll_be_report_by_text() {
    local text="$1"
    local message="$2"
    local result=""

    for _ in $(seq 1 90); do
        result="$(docker exec "$BE_DB_CONTAINER" psql -U postgres -d "$BE_DB_NAME" -Atc \
            "SELECT data->>'content' FROM activities WHERE data->>'type' = 'Flag' ORDER BY inserted_at DESC LIMIT 20;" || true)"

        if [[ "$result" == *"$text"* ]]; then
            return 0
        fi

        sleep 2
    done

    printf '%s\n' "$result" >&2
    fail "$message"
}

assert_public_timeline_missing() {
    local text="$1"
    local message="$2"
    local result

    result="$(http_form GET "$BE_BASE/api/v1/timelines/public?limit=40" "" 200)"

    if JSON_INPUT="$result" EXPECTED_TEXT="$text" python3 - <<'PY'
import json
import os

text = os.environ["EXPECTED_TEXT"]
for status in json.loads(os.environ["JSON_INPUT"]):
    if text in (status.get("content") or ""):
        raise SystemExit(1)
PY
    then
        return 0
    fi

    fail "$message"
}

# ------------------------------------------------------------------------------
# Native Bonfire state probes
# ------------------------------------------------------------------------------

# These probes call the same public application modules used by Bonfire's UI.
# They never write directly to Bonfire's tables, and they make the smoke test
# distinguish an accepted ActivityPub request from a real application change.

bonfire_local_follows_uri() {
    local uri="$1"
    local code

    code="
user = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\")

case Bonfire.Federate.ActivityPub.AdapterUtils.get_or_fetch_and_create_by_uri(\"$uri\") do
  {:ok, target} -> IO.puts(Bonfire.Social.Graph.Follows.following?(user, target))
  _other -> IO.puts(false)
end
"

    bonfire_rpc_value "$code"
}

bonfire_remote_follows_local() {
    local uri="$1"
    local code

    code="
user = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\")

case Bonfire.Federate.ActivityPub.AdapterUtils.get_or_fetch_and_create_by_uri(\"$uri\") do
  {:ok, follower} -> IO.puts(Bonfire.Social.Graph.Follows.following?(follower, user))
  _other -> IO.puts(false)
end
"

    bonfire_rpc_value "$code"
}

bonfire_remote_follows_local_group() {
    local follower_uri="$1"
    local group_id="$2"
    local code

    code="
case Bonfire.Common.Needles.get(\"$group_id\", skip_boundary_check: true) do
  {:ok, group} ->
    case Bonfire.Federate.ActivityPub.AdapterUtils.get_or_fetch_and_create_by_uri(\"$follower_uri\") do
      {:ok, follower} -> IO.puts(Bonfire.Social.Graph.Follows.following?(follower, group))
      _other -> raise \"Could not resolve the exact Group follower\"
    end

  _other ->
    raise \"Could not resolve the exact local Group\"
end
"

    bonfire_rpc_value "$code"
}

bonfire_local_liked_uri() {
    local uri="$1"
    local code

    code="
user = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\")

case Bonfire.Federate.ActivityPub.AdapterUtils.get_or_fetch_and_create_by_uri(\"$uri\") do
  {:ok, target} -> IO.puts(Bonfire.Social.Likes.liked?(user, target))
  _other -> IO.puts(false)
end
"

    bonfire_rpc_value "$code"
}

bonfire_remote_blocks_local() {
    local actor_uri="$1"
    local code

    code="
user = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\")

case Bonfire.Federate.ActivityPub.AdapterUtils.get_or_fetch_and_create_by_uri(\"$actor_uri\") do
  {:ok, blocker} ->
    IO.puts(Bonfire.Boundaries.Blocks.is_blocked?(user, :any, current_user: blocker))

  _other ->
    IO.puts(false)
end
"

    bonfire_rpc_value "$code"
}

bonfire_local_blocks_uri() {
    local uri="$1"
    local code

    code="
user = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\")

case Bonfire.Federate.ActivityPub.AdapterUtils.get_or_fetch_and_create_by_uri(\"$uri\") do
  {:ok, target} ->
    IO.puts(Bonfire.Boundaries.Blocks.is_blocked?(target, :any, current_user: user))

  _other ->
    IO.puts(false)
end
"

    bonfire_rpc_value "$code"
}

bonfire_block_uri() {
    local uri="$1"
    local code

    code="
user = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\")

case Bonfire.Federate.ActivityPub.AdapterUtils.get_or_fetch_and_create_by_uri(\"$uri\") do
  {:ok, target} ->
    case Bonfire.Boundaries.Blocks.block(target, nil, current_user: user) do
      {:ok, _result} -> IO.puts(Jason.encode!(%{ok: true}))
      other -> raise \"Could not block remote target: #{inspect(other)}\"
    end

  other ->
    raise \"Could not resolve remote block target: #{inspect(other)}\"
end
"

    bonfire_rpc_value "$code"
}

bonfire_unblock_uri() {
    local uri="$1"
    local code

    code="
user = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\")

case Bonfire.Federate.ActivityPub.AdapterUtils.get_or_fetch_and_create_by_uri(\"$uri\") do
  {:ok, target} ->
    case Bonfire.Boundaries.Blocks.unblock(target, nil, current_user: user) do
      {:ok, _result} -> IO.puts(Jason.encode!(%{ok: true}))
      other -> raise \"Could not unblock remote target: #{inspect(other)}\"
    end

  other ->
    raise \"Could not resolve remote unblock target: #{inspect(other)}\"
end
"

    bonfire_rpc_value "$code"
}

bonfire_cached_object_exists() {
    local uri="$1"
    local code

    code="
case ActivityPub.Object.get_cached(ap_id: \"$uri\") do
  {:ok, object} -> IO.puts(object.data[\"type\"] not in [\"Delete\", \"Tombstone\"])
  _other -> IO.puts(false)
end
"

    bonfire_rpc_value "$code"
}

bonfire_create_local_group() {
    local name="$1"
    local visibility="$2"
    local code

    case "$visibility" in global|nonfederated) ;; *) fail "Unexpected QA Group visibility" ;; esac

    code="
user = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\")
attrs = %{
  name: \"$name\",
  type: :group,
  character: %{username: \"unfathomably#{System.unique_integer([:positive])}\"},
  membership: \"open\",
  visibility: \"$visibility\",
  participation: \"anyone\"
}

case Bonfire.Classify.Categories.create(user, attrs, true) do
  {:ok, group} ->
    actor_ap_id =
      case ActivityPub.Actor.get_cached(pointer: group) do
        {:ok, actor} -> actor.ap_id
        _other -> nil
      end

    IO.puts(Jason.encode!(%{
      actor_ap_id: actor_ap_id,
      canonical_url: Bonfire.Common.URIs.canonical_url(group, preload_if_needed: true),
      id: group.id,
      type: group.type
    }))

  other ->
    raise \"Could not create local Bonfire group: #{inspect(other)}\"
end
"

    bonfire_rpc_value "$code"
}

bonfire_update_post() {
    local post_id="$1"
    local note="$2"
    local code

    code="
user = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\")

case Bonfire.Social.PostContents.edit(user, \"$post_id\", %{html_body: \"$note\"}) do
  {:ok, updated} ->
    IO.puts(Jason.encode!(%{id: updated.id, note: updated.html_body}))

  other ->
    raise \"Could not update ordinary post: #{inspect(other)}\"
end
"

    bonfire_rpc_value "$code"
}

bonfire_race_post_updates() {
    local post_id="$1"
    local first_note="$2"
    local second_note="$3"
    local code

    code="
results =
  [\"$first_note\", \"$second_note\"]
  |> Task.async_stream(
    fn note ->
      user = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\")
      Bonfire.Social.PostContents.edit(user, \"$post_id\", %{html_body: note})
    end,
    max_concurrency: 2,
    ordered: false,
    timeout: 60_000
  )
  |> Enum.to_list()

if Enum.all?(results, &match?({:ok, {:ok, _updated}}, &1)) do
  IO.puts(Jason.encode!(%{ok: true, updates: length(results)}))
else
  raise \"Concurrent ordinary post updates failed: #{inspect(results)}\"
end
"

    bonfire_rpc_value "$code"
}

poll_relationship_not_following() {
    local base="$1"
    local token="$2"
    local account_id="$3"
    local message="$4"

    poll_json_assert \
        "http_form GET '$base/api/v1/accounts/relationships?id[]=$account_id' '$token' 200" \
        'len(data) >= 1 and data[0].get("following") is not True and data[0].get("requested") is not True' \
        "$message" >/dev/null
}

poll_be_group_membership() {
    local group_id="$1"
    local acct="$2"
    local expected="$3"
    local message="$4"
    local result=""

    for _ in $(seq 1 90); do
        result="$(http_form GET \
            "$BE_BASE/api/v1/groups/$group_id/memberships" "$ALICE_TOKEN" 200 || true)"

        if JSON_INPUT="$result" EXPECTED_ACCT="$acct" EXPECTED_PRESENT="$expected" \
            python3 - <<'PY'
import json
import os

memberships = json.loads(os.environ["JSON_INPUT"])
acct = os.environ["EXPECTED_ACCT"]
present = any(
    item.get("account", {}).get("acct") == acct
    for item in memberships
)
expected = os.environ["EXPECTED_PRESENT"] == "true"
raise SystemExit(0 if present == expected else 1)
PY
        then
            return 0
        fi

        sleep 2
    done

    printf '%s\n' "$result" >&2
    fail "$message"
}

poll_be_object_count() {
    local ap_id="$1"
    local expected="$2"
    local message="$3"
    local result=""

    for _ in $(seq 1 90); do
        result="$(docker exec -i "$BE_DB_CONTAINER" \
            psql -U postgres -d "$BE_DB_NAME" -Atq \
            -v "object_ap_id=$ap_id" <<'SQL' || true
SELECT COUNT(*) FROM objects WHERE data->>'id' = :'object_ap_id';
SQL
        )"

        if [ "$result" = "$expected" ]; then
            return 0
        fi

        sleep 2
    done

    printf 'Observed object count for %s: %s\n' "$ap_id" "$result" >&2
    fail "$message"
}

be_object_json() {
    local ap_id="$1"

    docker exec "$BE_DB_CONTAINER" psql -U postgres -d "$BE_DB_NAME" -Atq \
        -v "object_ap_id=$ap_id" \
        -c "SELECT data::text FROM objects WHERE data->>'id' = :'object_ap_id' LIMIT 1;"
}

assert_remote_status_immutable() {
    local status_id="$1"
    local status body_file

    body_file="$WORK_DIR/remote-status-update-response.json"
    status="$(curl -sS -o "$body_file" -w '%{http_code}' -X PUT \
        -H "Authorization: Bearer $ALICE_TOKEN" \
        -H 'Accept: application/json' \
        --form-string 'status=Unauthorized remote object rewrite' \
        "$BE_BASE/api/v1/statuses/$status_id" || true)"

    case "$status" in
        403|404|422)
            return 0
            ;;
    esac

    printf 'Unexpected remote status update response (%s):\n' "$status" >&2
    cat "$body_file" >&2 || true
    fail "Unfathomably allowed a local user to update a remote-owned object"
}

check_bonfire_logs() {
    # The optional static UI cron is independent of the API workflow.
    # Keep the logs for that worker and fail on federation exceptions.
    local crash_pattern='panic:|segmentation fault|(^|[[:space:]])fatal error|level=(fatal|FATAL)|\[fatal\]|\[error\].*(FunctionClauseError|MatchError|ArgumentError|UndefinedFunctionError)'
    docker logs "$GTS_CONTAINER" >"$WORK_DIR/bonfire-final.log" 2>&1
    if grep -Ei "$crash_pattern" "$WORK_DIR/bonfire-final.log" |
        grep -Fv 'worker: "Bonfire.UI.Common.StaticGenerator"' >"$BONFIRE_REPORT_DIR/peer-crash-lines.log"; then
        head -c 10000 "$BONFIRE_REPORT_DIR/peer-crash-lines.log" >&2
        fail "Bonfire ValueFlows emitted an unclassified crash-level log line"
    fi
}

#
# Bonfire's default secure fetch requires a verified ActivityPub signature.
# The QA BE signs each canonical HTTPS URL using its native service actor.
# Curl reaches the fixture's loopback proxy, which supplies that canonical Host.
# The signing key stays inside the running BE process.
#
bonfire_signed_get() {
    local canonical_url="$1"
    local accept="$2"
    shift 2

    local local_url signed date signature
    local_url="$(python3 - "$GTS_BASE" "$GTS_HOST" "$canonical_url" <<'URL'
import sys
from urllib.parse import urlsplit, urlunsplit

base, host, uri = sys.argv[1:]
target = urlsplit(uri)
if target.scheme != "https" or target.netloc not in (host, host + ":443") or target.fragment:
    raise SystemExit("Expected a canonical HTTPS URL on the local Bonfire fixture")
local = urlsplit(base)
print(urlunsplit((local.scheme, local.netloc, target.path or "/", target.query, "")))
URL
    )" || return 1

    signed="$(docker exec \
        -e "SMOKE_BONFIRE_URI=$canonical_url" \
        -e "SMOKE_BE_NODE=matrix_be@$BE_APP_HOST" \
        "$BE_CONTAINER" env -u ELIXIR_ERL_OPTIONS elixir --sname matrix_probe --cookie "$SMOKE_BE_COOKIE" -e '
            server = System.fetch_env!("SMOKE_BE_NODE") |> String.to_atom()
            uri = System.fetch_env!("SMOKE_BONFIRE_URI")
            source = """
            actor = Pleroma.Web.ActivityPub.InternalFetchActor.get_actor()
            request = %Tesla.Env{method: :get, url: uri, headers: []}
            with {:ok, signed} <- Pleroma.Object.Fetcher.resign_fetch_request(request, actor) do
              headers = Map.new(signed.headers)
              {Map.fetch!(headers, "date"), Map.fetch!(headers, "signature")}
            end
            """

            case :rpc.call(server, Code, :eval_string, [source, [uri: uri]]) do
              {{date, signature}, _binding} when is_binary(date) and is_binary(signature) ->
                IO.puts("SMOKE_FETCH_DATE=" <> date)
                IO.puts("SMOKE_FETCH_SIGNATURE=" <> signature)

              _ ->
                IO.puts(:stderr, "Unfathomably did not sign the Bonfire fixture request")
                System.halt(1)
            end
        ')" || {
        printf '%s\n' 'Bonfire secure-fetch signing RPC exited unsuccessfully' >&2
        return 1
    }
    # The VM may emit startup notices before the two signing results.
    date="$(printf '%s\n' "$signed" | sed -n 's/^SMOKE_FETCH_DATE=//p')"
    signature="$(printf '%s\n' "$signed" | sed -n 's/^SMOKE_FETCH_SIGNATURE=//p')"
    if [ -z "$date" ] || [ -z "$signature" ]; then
        printf '%s\n' 'Bonfire secure-fetch signing RPC did not return both headers' >&2
        return 1
    fi

    curl -sS "$@" -H "Accept: $accept" -H "Date: $date" \
        -H "Signature: $signature" "$local_url"
}

bonfire_local_url() {
    local canonical_url="$1"

    python3 - "$GTS_BASE" "$canonical_url" <<'PY'
import sys
import urllib.parse

base = sys.argv[1]
url = urllib.parse.urlsplit(sys.argv[2])
path = url.path or "/"
if url.query:
    path += "?" + url.query
print(base + path)
PY
}

bonfire_remote_proposal_state() {
    local title="$1"
    local code

    code="
import Ecto.Query

rows =
  Bonfire.Common.Repo.all(
    from proposal in ValueFlows.Proposal,
      left_join: proposed_intent in ValueFlows.Proposal.ProposedIntent,
      on: proposed_intent.published_in_id == proposal.id,
      left_join: intent in ValueFlows.Planning.Intent,
      on: intent.id == proposed_intent.publishes_id,
      where: proposal.name == \"$title\",
      select: {proposal, proposed_intent, intent}
  )

base = %{
  active_count: Enum.count(rows, fn {proposal, _proposed_intent, _intent} -> is_nil(proposal.deleted_at) end),
  deleted_count: Enum.count(rows, fn {proposal, _proposed_intent, _intent} -> not is_nil(proposal.deleted_at) end),
  row_count: length(rows)
}

state =
  case Enum.filter(rows, fn {proposal, _proposed_intent, _intent} -> is_nil(proposal.deleted_at) end) do
    [{proposal, %ValueFlows.Proposal.ProposedIntent{} = proposed_intent,
      %ValueFlows.Planning.Intent{} = intent}] ->
      intent = Bonfire.Common.Repo.preload(intent, :provider)

      Map.merge(base, %{
        action: intent.action_id,
        intent_finished: intent.finished,
        intent_name: intent.name,
        intent_uri: Bonfire.Common.URIs.canonical_url(intent, preload_if_needed: true),
        native_graph: true,
        proposal_native_id: proposal.id,
        edge_native_id: proposed_intent.id,
        intent_native_id: intent.id,
        cached_pointer_id:
          case ActivityPub.Object.get_cached(ap_id: Bonfire.Common.URIs.canonical_url(proposal, preload_if_needed: true)) do
            {:ok, object} -> object.pointer_id
            _ -> nil
          end,
        note: proposal.note,
        proposal_uri: Bonfire.Common.URIs.canonical_url(proposal, preload_if_needed: true),
        proposed_intent_uri:
          Bonfire.Common.URIs.canonical_url(proposed_intent, preload_if_needed: true),
        provider_uri:
          case intent.provider do
            nil -> nil
            provider -> Bonfire.Common.URIs.canonical_url(provider, preload_if_needed: true)
          end,
        receiver_id: intent.receiver_id,
        reciprocal: proposed_intent.reciprocal
      })

    _other ->
      Map.put(base, :native_graph, false)
  end

IO.puts(Jason.encode!(state))
"

    bonfire_rpc_value "$code"
}

# Both observations are tied to the original Proposal AP ID and native IDs.
# The signed sender and receiver activity IDs must match before checking rows.
unfathomably_proposal_update_sender() {
    local uri="$1"
    docker exec -i "$BE_DB_CONTAINER" psql -U postgres -d "$BE_DB_NAME" \
        -At -v ON_ERROR_STOP=1 -v uri="$uri" -v inbox="https://$GTS_HOST/pub/shared_inbox" <<'SQL'
SELECT COALESCE(json_agg(row_to_json(checked) ORDER BY checked.id), '[]')
FROM (
    SELECT id, state, wire->>'id' AS activity_id,
           wire->'object'->>'state' AS proposal_state,
           state = 'cancelled' AND EXISTS (
               SELECT FROM unnest(errors) AS attempt(error)
               WHERE strpos(attempt.error->>'error', ':bonfire_valueflows_terminal_update') > 0
           ) AS compatibility_cancelled,
           EXISTS (
               SELECT FROM jsonb_array_elements(
                   CASE jsonb_typeof(wire->'object'->'publishes')
                     WHEN 'array' THEN wire->'object'->'publishes'
                     ELSE '[]'::jsonb
                   END
               ) AS edge
               WHERE edge->>'id' = :'uri' || '#proposed-intent'
                 AND edge->'publishes'->>'id' = :'uri' || '#intent'
                 AND edge->'publishes'->'finished' = 'true'::jsonb
           ) AS native_finished
    FROM (
        SELECT id, state, errors, (args->'params'->>'json')::jsonb AS wire
        FROM oban_jobs
        WHERE worker = 'Pleroma.Workers.PublisherWorker'
          AND args->'params'->>'inbox' = :'inbox'
    ) AS delivered
    WHERE wire->>'type' = 'Update' AND wire->'object'->>'id' = :'uri'
) AS checked;
SQL
}

bonfire_proposal_update_peer() {
    local uri="$1" activity_id="$2" encoded_ids proposal_id intent_id edge_id
    local -a uuid_ids
    # Needle presents ULIDs in Elixir; PostgreSQL stores the same IDs as UUIDs.
    # Convert only the three already-validated native identifiers.
    encoded_ids="$(python3 - "$3" "$4" "$5" <<'PYID'
from uuid import UUID
import sys

alphabet = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
for ulid in sys.argv[1:]:
    if len(ulid) != 26 or ulid[0] not in alphabet[:8]:
        raise SystemExit("Invalid native ULID")
    value = 0
    for character in ulid:
        value = value * len(alphabet) + alphabet.index(character)
    print(UUID(int=value))
PYID
)"
    mapfile -t uuid_ids <<<"$encoded_ids"
    [ "${#uuid_ids[@]}" -eq 3 ] || return 1
    proposal_id="${uuid_ids[0]}"
    intent_id="${uuid_ids[1]}"
    edge_id="${uuid_ids[2]}"
    docker exec -i "$BONFIRE_DB_CONTAINER" psql \
        -U "$BONFIRE_DB_USER" -d "$BONFIRE_DB_NAME" -At -v ON_ERROR_STOP=1 \
        -v uri="$uri" -v activity_id="$activity_id" -v proposal_id="$proposal_id" \
        -v intent_id="$intent_id" -v edge_id="$edge_id" <<'SQL'
WITH jobs AS (
    SELECT id, state, attempt, worker, cardinality(errors) AS error_count,
           args->'params'->>'id' AS activity_id
    FROM oban_jobs
    WHERE args->'params'->>'id' = :'activity_id'
      AND args->'params'->>'type' = 'Update'
      AND COALESCE(args->'params'->'object'->>'id', args->'params'->>'object') = :'uri'
), edge AS (
    SELECT deleted_at IS NULL AS active
    FROM vf_proposed_intent
    WHERE id = :'edge_id' AND publishes_id = :'intent_id'
      AND published_in_id = :'proposal_id'
)
SELECT json_build_object(
    'jobs', COALESCE((SELECT json_agg(row_to_json(jobs) ORDER BY id) FROM jobs), '[]'),
    'proposal_active', (SELECT deleted_at IS NULL FROM vf_proposal WHERE id = :'proposal_id'),
    'active_proposals_at_exact_identity', (
        SELECT count(DISTINCT proposal.id)
        FROM vf_proposal AS proposal
        JOIN ap_object AS cached ON cached.pointer_id = proposal.id
        WHERE cached.is_object AND cached.data->>'id' = :'uri' AND proposal.deleted_at IS NULL
    ),
    'edge_active', (SELECT active FROM edge),
    'intent_active', (SELECT deleted_at IS NULL FROM vf_intent WHERE id = :'intent_id'),
    'intent_finished', (SELECT finished FROM vf_intent WHERE id = :'intent_id'),
    'active_proposal_references', (
        SELECT count(*) FROM vf_proposed_intent
        WHERE publishes_id = :'intent_id' AND deleted_at IS NULL
    ),
    'proposal_pointer_matches', EXISTS (
        SELECT FROM ap_object WHERE is_object AND data->>'id' = :'uri'
          AND pointer_id = :'proposal_id'
    ),
    'intent_pointer_matches', EXISTS (
        SELECT FROM ap_object WHERE is_object AND data->>'id' = :'uri' || '#intent'
          AND pointer_id = :'intent_id'
    )
);
SQL
}

unfathomably_exact_delete_sender() {
    local object_uri="$1" inbox="$2"
    docker exec -i "$BE_DB_CONTAINER" psql -U postgres -d "$BE_DB_NAME" \
        -At -v ON_ERROR_STOP=1 -v object_uri="$object_uri" -v inbox="$inbox" <<'SQL'
SELECT COALESCE(json_agg(row_to_json(j) ORDER BY j.id), '[]')
FROM (
  SELECT id, state, (args->'params'->>'json')::jsonb->>'id' AS delete_id
  FROM oban_jobs
  WHERE worker = 'Pleroma.Workers.PublisherWorker'
    AND args->'params'->>'inbox' = :'inbox'
    AND (args->'params'->>'json')::jsonb->>'type' = 'Delete'
    AND COALESCE(
      (args->'params'->>'json')::jsonb->'object'->>'id',
      (args->'params'->>'json')::jsonb->>'object'
    ) = :'object_uri'
) AS j;
SQL
}

bonfire_exact_delete_state() {
    local proposal_id="$1" edge_id="$2" intent_id="$3" object_uri="$4" delete_id="$5"
    local code receiver_jobs
    code="
r = Bonfire.Common.Repo
state = fn schema, id ->
  case r.get(schema, id) do
    nil -> \"absent\"
    record -> if Map.get(record, :deleted_at), do: \"deleted\", else: \"present\"
  end
end
cached =
  case ActivityPub.Object.get_cached(ap_id: \"$object_uri\") do
    {:ok, object} -> %{type: object.data[\"type\"], pointer: object.pointer_id}
    _ -> %{type: nil, pointer: nil}
  end
IO.puts(Jason.encode!(%{
  proposal: state.(ValueFlows.Proposal, \"$proposal_id\"),
  edge: state.(ValueFlows.Proposal.ProposedIntent, \"$edge_id\"),
  intent: state.(ValueFlows.Planning.Intent, \"$intent_id\"),
  cached: cached
}))
"
    receiver_jobs="$(docker exec -i "$BONFIRE_DB_CONTAINER" psql \
        -U "$BONFIRE_DB_USER" -d "$BONFIRE_DB_NAME" -At -v ON_ERROR_STOP=1 \
        -v object_uri="$object_uri" -v delete_id="$delete_id" <<'SQL'
SELECT COALESCE(json_agg(row_to_json(j) ORDER BY j.id), '[]')
FROM (
  SELECT id, state, attempt, args->'params'->>'id' AS delete_id,
    cardinality(errors) AS error_count
  FROM oban_jobs
  WHERE worker = 'ActivityPub.Federator.Workers.ReceiverWorker'
    AND args->>'op' = 'incoming_ap_doc'
    AND args->'params'->>'type' = 'Delete'
    AND args->'params'->>'id' = :'delete_id'
    AND COALESCE(args->'params'->'object'->>'id', args->'params'->>'object') = :'object_uri'
) AS j;
SQL
)"
    bonfire_rpc_value "$code" | python3 -c '
import json,sys
native=json.load(sys.stdin)
native["receiver_jobs"]=json.loads(sys.argv[1])
print(json.dumps(native,separators=(",",":")))
' "$receiver_jobs"
}

bonfire_create_native_proposal() {
    local title="$1"
    local note="$2"
    local code

    code="
user = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\")

{:ok, intent} =
  ValueFlows.Planning.Intent.Intents.create(user, %{
    action: \"use\",
    name: \"$title\",
    note: \"$note\",
    provider: user
  })

{:ok, proposal} =
  ValueFlows.Proposal.Proposals.create(user, %{
    name: \"$title\",
    note: \"$note\"
  })

{:ok, _proposed_intent} =
  ValueFlows.Proposal.ProposedIntents.propose_intent(
    proposal,
    intent,
    %{reciprocal: false}
  )

#
# Stock Bonfire publishes Proposal creation before its separately-created
# ProposedIntent edge exists.  A normal Proposal update makes the complete
# native graph authoritative without constructing ActivityPub JSON in the
# harness.
#
{:ok, proposal} = ValueFlows.Proposal.Proposals.update(proposal, %{note: \"$note\"})

IO.puts(Jason.encode!(%{
  intent_uri: Bonfire.Common.URIs.canonical_url(intent, preload_if_needed: true),
  proposal_id: proposal.id,
  proposal_uri: Bonfire.Common.URIs.canonical_url(proposal, preload_if_needed: true)
}))
"

    bonfire_rpc_value "$code"
}

unfathomably_private_intent_delete_sender() {
    local uri="$1"
    docker exec -i "$BE_DB_CONTAINER" psql -U postgres -d "$BE_DB_NAME" \
        -At -v ON_ERROR_STOP=1 -v uri="$uri" -v peer="https://$GTS_HOST/" <<'SQL'
SELECT COALESCE(json_agg(row_to_json(deliveries) ORDER BY deliveries.id), '[]')
FROM (
    SELECT id, state, wire->>'id' AS activity_id,
           (wire->'to' ? 'https://www.w3.org/ns/activitystreams#Public'
            OR wire->'cc' ? 'https://www.w3.org/ns/activitystreams#Public') IS TRUE AS public
    FROM (
        SELECT id, state, (args->'params'->>'json')::jsonb AS wire
        FROM oban_jobs
        WHERE worker = 'Pleroma.Workers.PublisherWorker'
          AND left(args->'params'->>'inbox', length(:'peer')) = :'peer'
    ) AS published
    WHERE wire->>'type' = 'Delete'
      AND COALESCE(wire->'object'->>'id', wire->>'object') = :'uri'
) AS deliveries;
SQL
}

bonfire_private_intent_after_delete() {
    local uri="$1" intent_id="$2" activity_id="$3" state jobs
    jobs="$(docker exec -i "$BONFIRE_DB_CONTAINER" psql \
        -U "$BONFIRE_DB_USER" -d "$BONFIRE_DB_NAME" -At -v ON_ERROR_STOP=1 \
        -v uri="$uri" -v activity_id="$activity_id" <<'SQL'
SELECT COALESCE(json_agg(row_to_json(received) ORDER BY received.id), '[]')
FROM (
    SELECT id, worker, state, attempt, cardinality(errors) AS error_count
    FROM oban_jobs
    WHERE args->'params'->>'type' = 'Delete'
      AND args->'params'->>'id' = :'activity_id'
      AND COALESCE(args->'params'->'object'->>'id',args->'params'->>'object') = :'uri'
) AS received;
SQL
)"
    state="$(bonfire_rpc_value "
intent = Bonfire.Common.Repo.get(ValueFlows.Planning.Intent, \"$intent_id\")
organizer = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\")
accessible = match?({:ok, %ValueFlows.Planning.Intent{}},
  ValueFlows.Planning.Intent.Intents.by_id(\"$intent_id\", organizer))
cache_type =
  case ActivityPub.Object.get_cached(ap_id: \"$uri\") do
    {:ok, object} -> object.data[\"type\"]
    _ -> nil
  end
IO.puts(Jason.encode!(%{native_active: is_map(intent) and is_nil(intent.deleted_at),
                        organizer_accessible: accessible, cache_type: cache_type}))
")"
    printf '%s\n' "$state" | python3 -c '
import json
import sys
state = json.load(sys.stdin)
state["jobs"] = json.loads(sys.argv[1])
print(json.dumps(state, separators=(",", ":")))
' "$jobs"
}

bonfire_commitment_delivery_state() {
    local commitment_uri="$1"
    local code

    code="
native_commitment_count =
  Bonfire.Common.Repo.aggregate(ValueFlows.Planning.Commitment, :count, :id)

case ActivityPub.Object.get_cached(ap_id: \"$commitment_uri\") do
  {:ok, object} ->
    pointable =
      case object.pointer_id do
        pointer_id when is_binary(pointer_id) ->
          case Bonfire.Common.Needles.get(pointer_id, skip_boundary_check: true) do
            {:ok, %{} = record} -> record
            %{} = record -> record
            _other -> nil
          end

        _other ->
          nil
      end

    recipients = List.wrap(object.data[\"to\"]) ++ List.wrap(object.data[\"cc\"])
    {visible_to_organizer, visible_to_guest, visible_to_unrelated} =
      case pointable do
        %ValueFlows.Planning.Intent{id: id} ->
          organizer = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\")
          unrelated = Bonfire.Me.Users.by_username!(\"matrix_unrelated\")
          users = Bonfire.Common.Repo.preload([organizer, unrelated], :instance_admin)
          true = Enum.all?(users, &is_nil(&1.instance_admin))
          {match?({:ok, %ValueFlows.Planning.Intent{}}, ValueFlows.Planning.Intent.Intents.by_id(id, organizer)),
           match?({:ok, %ValueFlows.Planning.Intent{}}, ValueFlows.Planning.Intent.Intents.by_id(id, nil)),
           match?({:ok, %ValueFlows.Planning.Intent{}}, ValueFlows.Planning.Intent.Intents.by_id(id, unrelated))}

        _ ->
          {nil, nil, nil}
      end

    IO.puts(Jason.encode!(%{
      action: object.data[\"action\"],
      native_id: if(is_map(pointable), do: pointable.id, else: nil),
      local_record: is_map(pointable),
      local_type: if(is_map(pointable), do: inspect(pointable.__struct__), else: nil),
      native_commitment_count: native_commitment_count,
      provider: object.data[\"provider\"],
      public: \"https://www.w3.org/ns/activitystreams#Public\" in recipients,
      receiver: object.data[\"receiver\"],
      satisfies: object.data[\"satisfies\"],
      target: object.data[\"target\"],
      visible_to_organizer: visible_to_organizer,
      visible_to_guest: visible_to_guest,
      visible_to_unrelated: visible_to_unrelated,
      types: List.wrap(object.data[\"type\"])
    }))

  _other ->
    IO.puts(Jason.encode!(%{
      local_record: false,
      native_commitment_count: native_commitment_count,
      types: []
    }))
end
"

    bonfire_rpc_value "$code"
}

# The integration matrix is assembled below these bootstrap helpers. The
# generated Cooperation image includes compatibility rewrites and must not be
# promoted as stock-peer evidence.

# Read the stored Proposal graph. The status projection only exposes a
# subset of the extension fields, while this check needs its publishes list.
be_object_data() {
    local uri="$1"
    docker exec -i "$BE_DB_CONTAINER" psql -U postgres -d "$BE_DB_NAME" \
        -At -v ON_ERROR_STOP=1 -v "uri=$uri" <<'SQL'
SELECT data FROM objects WHERE data->>'id' = :'uri';
SQL
}

try_resolve_status_id() {
    local base_url="$1"
    local token="$2"
    local uri="$3"
    local search_json

    search_json="$(http_form GET \
        "$base_url/api/v2/search?q=$(urlencode "$uri")&resolve=true&limit=4" \
        "$token" 200)"

    SEARCH_JSON="$search_json" EXPECTED_URI="$uri" python3 - <<'PY'
import json
import os


def urls(value):
    if isinstance(value, str):
        return [value]
    if isinstance(value, dict):
        return [item for item in (value.get("href"), value.get("url")) if isinstance(item, str)]
    if isinstance(value, list):
        result = []
        for item in value:
            result.extend(urls(item))
        return result
    return []


data = json.loads(os.environ["SEARCH_JSON"])
expected = os.environ["EXPECTED_URI"]

for status in data.get("statuses", []):
    candidates = [status.get("uri")] + urls(status.get("url"))
    if expected in candidates and status.get("id"):
        print(status["id"])
        break
PY
}

# The separate scalar importer experiment is kept in QA evidence. The
# release scenario uses the Group rendered by an unmodified backend.
qualify_mixed_group_attribution() {
    local group group_id uri actor outcome
    local moderator_uri="$1"
    group="$(http_form POST "$BE_BASE/api/v1/groups" "$ALICE_TOKEN" 200 \
        "display_name=Bonfire mixed attribution control" \
        "name=bonfire_mixed_control" \
        "note=Isolated Group attribution control." \
        "locked=false")"
    uri="$(json_get "$group" ap_id)"
    group_id="$(json_get "$group" id)"
    actor="$(curl -fsS --max-time 8 -H 'Accept: application/activity+json' \
        "$BE_BASE/users/bonfire_mixed_control")"
    json_assert "$actor" \
        "data.get('id') == '$uri' and data.get('type') == 'Group' and data.get('attributedTo') == ['$uri/collections/moderators', '$moderator_uri']" \
        "Unfathomably did not advertise the mixed Group attribution"
    printf 'BONFIRE_ATTRIBUTION_WIRE mixed %s %s/collections/moderators\n' "$uri" "$uri"

    # Bound the import in the receiving VM. A client timeout would leave
    # the remote work running and could change the next receipt.
    outcome="$(bonfire_rpc_value "
Process.flag(:trap_exit, true)
task = Task.async(fn ->
  Bonfire.Federate.ActivityPub.AdapterUtils.get_or_fetch_and_create_by_uri(\"$uri\")
end)
result = Task.yield(task, 12_000) || Task.shutdown(task, :brutal_kill)
state =
  case result do
    {:ok, {:ok, %Bonfire.Classify.Category{type: :group}}} -> \"group\"
    {:ok, {:ok, %Bonfire.Classify.Category{}}} -> \"category\"
    {:ok, {:ok, _}} -> \"other_object\"
    {:ok, {:error, _}} -> \"rejected\"
    {:exit, _} -> \"process_exit\"
    nil -> \"timeout\"
    _ -> \"other_result\"
  end
IO.puts(Jason.encode!(%{result: state}))
")"
    printf 'BONFIRE_ATTRIBUTION_IMPORT mixed %s\n' "$outcome"
    if [ "$(json_get "$outcome" result)" = group ]; then
        bonfire_follow_uri "$uri" >/dev/null
        poll_be_group_membership "$group_id" "$GTS_USERNAME@$GTS_HOST" true \
            "Unfathomably did not retain the mixed-attribution Group Follow"
        printf '%s\n' BONFIRE_MIXED_GROUP_FOLLOW=PASS
        bonfire_unfollow_uri "$uri" >/dev/null
        poll_be_group_membership "$group_id" "$GTS_USERNAME@$GTS_HOST" false \
            "Unfathomably retained the mixed-attribution membership after Undo"
        printf '%s\n' BONFIRE_MIXED_GROUP_UNDO=PASS
    fi
}


run_bonfire_valueflows_smoke() {
    local nodeinfo_links nodeinfo_href nodeinfo actor_details bonfire_actor actor_json
    local actor_outbox outbox_json actor_followers followers_json webfinger
    local be_credentials alice_ap_id bonfire_account_id
    local be_group be_group_id be_group_ap_id group_memberships local_group local_group_id
    local local_group_actor local_group_actor_json local_group_status
    local local_group_account local_group_account_id local_group_follow local_group_relationship
    local event_note event_details event_id event_uri event_status_id event_status event_agreement
    local coordination_catalog coordination_title browser_result browser_reply_id browser_reply_uri
    local authored_title authored_result authored_id authored_uri authored_status
    local authored_status_acct authored_transition authored_finished_state
    local authored_origin_state authored_deleted_state
    local stock_offer_title stock_offer_note stock_offer stock_offer_uri stock_offer_intent_uri
    local stock_offer_status_id stock_offer_status stock_offer_status_acct
    local commitment_note commitment_result commitment_uri commitment_state
    local attempted_event_note updated_event deleted_event
    local be_text be_post be_post_id be_post_uri bonfire_comment_text
    local bonfire_comment bonfire_comment_id bonfire_comment_uri bonfire_comment_be_id
    local bonfire_text bonfire_post_body bonfire_post bonfire_post_id bonfire_post_uri
    local bonfire_status_id
    local post_race_note_a post_race_note_b final_post_note updated_post
    local resource_reference_count bonfire_origin_status
    local be_reply_text be_reply be_reply_id be_reply_uri
    local private_text private_post private_post_id private_status_id
    local bonfire_report_text be_report_text
    local be_block bonfire_local_block relationship
    local BONFIRE_ORIGIN_STOCK_STATE BONFIRE_ORIGIN_LIFECYCLE BONFIRE_PARTICIPATION_FALLBACK
    local BONFIRE_NATIVE_OUTBOUND BONFIRE_EVENT_UI BONFIRE_PARTICIPATION_BROWSER
    local BONFIRE_HUMAN_WORKFLOW
    local BONFIRE_NATIVE_OUTBOUND_REPORT BONFIRE_EVENT_UI_REPORT BONFIRE_PARTICIPATION_REPORT
    local BONFIRE_HUMAN_WORKFLOW_REPORT

    BONFIRE_ORIGIN_STOCK_STATE=not_tested
    BONFIRE_ORIGIN_LIFECYCLE=not_tested
    BONFIRE_PARTICIPATION_FALLBACK=stock_limitation
    BONFIRE_PARTICIPATION_NATIVE_INTENT=failed
    BONFIRE_PROPOSAL_OUTBOUND=failed
    BONFIRE_NATIVE_OUTBOUND=failed
    BONFIRE_EVENT_UI=failed
    BONFIRE_PARTICIPATION_BROWSER=failed
    BONFIRE_HUMAN_WORKFLOW=failed

    write_be_secret
    write_proxy_configs

    if [ -e "$BONFIRE_REPORT_DIR" ]; then
        fail "Refusing to overwrite an existing Bonfire report directory"
    fi
    mkdir -m 700 -- "$BONFIRE_REPORT_DIR"
    log "Checking published Bonfire Coordination image identity"
    prepare_bonfire_image

    log "Creating isolated Bonfire ValueFlows federation network"
    docker rm -f -v \
        "$GTS_PROXY_CONTAINER" \
        "$GTS_CONTAINER" \
        "$BONFIRE_DB_CONTAINER" \
        "$BE_PROXY_CONTAINER" \
        "$BE_CONTAINER" \
        "$BE_DB_CONTAINER" >/dev/null 2>&1 || true
    docker network rm "$NETWORK" >/dev/null 2>&1 || true
    docker volume rm "$BONFIRE_DB_VOLUME" >/dev/null 2>&1 || true
    docker network create --internal "$NETWORK" >/dev/null
    prepare_smoke_tls
    prepare_bonfire_ca_bundle

    log "Starting databases and published Bonfire Coordination"
    docker run -d \
        --name "$BE_DB_CONTAINER" \
        --hostname "$BE_DB_CONTAINER" \
        --network "$NETWORK" \
        --network-alias "$BE_DB_CONTAINER" \
        -e "POSTGRES_PASSWORD=$BE_DB_PASSWORD" \
        "$POSTGRES_IMAGE" >/dev/null
    wait_postgres
    prepare_database
    start_bonfire_valueflows
    local peer_mounts
    peer_mounts="$(docker inspect "$GTS_CONTAINER" --format '{{range .Mounts}}{{println .Destination .RW}}{{end}}')"
    printf '%s\n' "$peer_mounts" >"$BONFIRE_REPORT_DIR/runtime-mounts.tsv"
    [ "$peer_mounts" = '/etc/ssl/certs/ca-certificates.crt false' ] ||
        fail "Bonfire has a mount other than the fixture CA"
    [ "$(docker inspect --format '{{.Image}}' "$GTS_CONTAINER")" = "$BONFIRE_IMAGE_ID" ] ||
        fail "The running Bonfire image does not match the published pin"
    printf '%s\n' BONFIRE_STOCK_PEER_MOUNTS=PASS

    # The released health endpoint may bind even when a background
    # migration has failed. Check shipped schema state independently.
    wait_bonfire_valueflows
    # Check the native relation the application needs. A later stock release
    # can repair the schema under a new migration or consolidate its ledger.
    local timespan
    timespan="$(docker exec "$BONFIRE_DB_CONTAINER" psql -X -U "$BONFIRE_DB_USER" \
        -d "$BONFIRE_DB_NAME" -At -v ON_ERROR_STOP=1 -c \
        "SELECT to_regclass('bonfire_data_time_span') IS NOT NULL
             AND to_regclass('vf_event_view') IS NOT NULL;")"
    printf '%s\n' "BONFIRE_STOCK_TIMESPAN=$timespan"
    [ "$timespan" = t ] || fail "Published Bonfire lacks the ValueFlows TimeSpan table or EconomicEvent view"

    bonfire_rpc '
registry = Bonfire.Federate.ActivityPub.FederationModules
requests = [
  {"Create", ["ValueFlows:Commitment", "ValueFlows:Intent", "Note"]},
  {"Update", ["ValueFlows:Proposal", "maid:Offer"]},
  {"Create", "Note"},
  {"Update", "Note"},
  "ValueFlows:EconomicEvent"
]
expected = [
  {:ok, ValueFlows.Planning.Intent.Intents},
  {:ok, ValueFlows.Proposal.Proposals},
  {:ok, Bonfire.Posts},
  {:ok, Bonfire.Posts},
  {:ok, ValueFlows.EconomicEvent.EconomicEvents}
]
results = Enum.map(requests, &registry.federation_module/1)
for {request, result} <- Enum.zip(requests, results) do
  IO.inspect({request, result}, label: "BONFIRE_STOCK_RECEIVER")
end
^expected = results
IO.puts("BONFIRE_STOCK_REGISTRY=PASS")
' | tee "$BONFIRE_REPORT_DIR/runtime-registry.log"
    # This release compiles federation off in prod.exs. The native
    # instance setting is the same setting offered in the admin panel.
    log "Enabling federation on the disposable Bonfire instance"
    bonfire_rpc '
      case Bonfire.Common.Settings.put(
             [:activity_pub, :instance, :federating], true,
             scope: :instance, skip_boundary_check: true
           ) do
        {:ok, _} ->
          unless ActivityPub.Config.federating?() and
                   ActivityPub.Config.signed_fetch_required() == :except_public_actors do
            raise "Unexpected federation or secure fetch setting"
          end
          IO.puts("BONFIRE_FIXTURE_FEDERATING=PASS")

        _ -> raise "Could not enable federation on the disposable instance"
      end
    ' | sed -n '/^BONFIRE_FIXTURE_FEDERATING=PASS$/p'

    log "Creating native Bonfire account"
    # Bonfire grants instance administration to the first local account.
    # Keep both actors used to check Intent access in the ordinary-user class.
    GTS_USERNAME=matrix_bootstrap_admin bonfire_create_user >/dev/null
    actor_details="$(bonfire_create_user)"
    GTS_USERNAME=matrix_unrelated bonfire_create_user >/dev/null
    bonfire_actor="$(json_get "$actor_details" canonical_url)"
    [ -n "$bonfire_actor" ] || fail "Bonfire did not return its canonical actor URL"

    log "Proving Bonfire discovery, content negotiation, and canonical HTTPS identity"
    nodeinfo_links="$(http_form GET "$GTS_BASE/.well-known/nodeinfo" "" 200)"
    nodeinfo_href="$(json_get "$nodeinfo_links" links.0.href)"
    json_assert "$nodeinfo_links" \
        "len(data.get('links', [])) >= 1 and data.get('links', [])[0].get('href', '').startswith('https://$GTS_HOST/')" \
        "Bonfire NodeInfo discovery did not expose a canonical HTTPS endpoint"
    nodeinfo="$(http_form GET "$(bonfire_local_url "$nodeinfo_href")" "" 200)"
    json_assert "$nodeinfo" \
        "'bonfire' in data.get('software', {}).get('name', '').lower() and 'activitypub' in data.get('protocols', [])" \
        "Bonfire NodeInfo did not identify the stock federated application"

    webfinger="$(http_form GET \
        "$GTS_BASE/.well-known/webfinger?resource=acct:$GTS_USERNAME@$GTS_HOST" "" 200)"
    json_assert "$webfinger" \
        "data.get('subject') == 'acct:$GTS_USERNAME@$GTS_HOST' and any(item.get('href') == '$bonfire_actor' for item in data.get('links', []))" \
        "Bonfire WebFinger did not expose the canonical actor"

    log "Migrating and starting Unfathomably"
    migrate_and_create_be_user alice "alice@$BE_HOST"
    start_be
    start_be_proxy
    wait_be
    local publisher_sha
    publisher_sha="$(docker exec "$BE_CONTAINER" sha256sum /work/lib/pleroma/web/activity_pub/publisher.ex | cut -d' ' -f1)"
    [ "$publisher_sha" = "$BONFIRE_PUBLISHER_SHA256" ] ||
        fail "The running sender differs from the canonical publisher"
    printf '%s\n' "BONFIRE_CANONICAL_PUBLISHER=$publisher_sha"
    ALICE_TOKEN="$(create_be_token alice)"
    be_credentials="$(http_form GET \
        "$BE_BASE/api/v1/accounts/verify_credentials" "$ALICE_TOKEN" 200)"
    alice_ap_id="$(json_get "$be_credentials" pleroma.ap_id)"

    log "Checking public actor and collection signature requirements"
    actor_json="$(curl --fail -sS -H 'Accept: application/activity+json' \
        "$(bonfire_local_url "$bonfire_actor")")"
    json_assert "$actor_json" \
        "data.get('id') == '$bonfire_actor' and data.get('type') == 'Person' and data.get('preferredUsername') == '$GTS_USERNAME'" \
        "Bonfire did not serve the public Person under its default secure fetch mode"
    curl --fail -sS -H 'Accept: application/ld+json; profile="https://www.w3.org/ns/activitystreams"' \
        "$(bonfire_local_url "$bonfire_actor")" >/dev/null
    actor_outbox="$(json_get "$actor_json" outbox)"
    actor_followers="$(json_get "$actor_json" followers)"

    local collection_url unsigned_status
    for collection_url in "$actor_outbox" "$actor_followers"; do
        unsigned_status="$(curl -sS -o /dev/null -w '%{http_code}' \
            -H 'Accept: application/activity+json' "$(bonfire_local_url "$collection_url")")"
        [ "$unsigned_status" = 401 ] || \
            fail "Bonfire's protected collection returned HTTP $unsigned_status to an unsigned request"
    done
    printf '%s\n' BONFIRE_UNSIGNED_COLLECTIONS_401=PASS

    # Check the signer's public key through Bonfire's own HTTP client. This
    # isolates DNS, TLS and the private-fixture host allowance from the
    # inbound signature verifier.
    bonfire_rpc "
      uri = \"https://$BE_HOST/internal/fetch\"
      case ActivityPub.Federator.HTTP.get(uri, [{\"accept\", \"application/activity+json\"}]) do
        {:ok, %{status: status}} ->
          IO.puts(\"BONFIRE_FETCH_SIGNER_HTTP=#{status}\")

        {:error, reason} ->
          reason = inspect(reason)
          category =
            cond do
              String.contains?(reason, [\"unknown_ca\", \"bad_cert\", \"tls_alert\"]) -> \"tls\"
              String.contains?(reason, [\"nxdomain\", \"econnrefused\", \"timeout\"]) -> \"connection\"
              String.contains?(reason, [\"ssrf\", \"private\", \"forbidden\"]) -> \"private_address\"
              true -> \"other\"
            end
          IO.puts(\"BONFIRE_FETCH_SIGNER_ERROR=#{category}\")
      end
    "

    local signed_status
    signed_status="$(bonfire_signed_get "$actor_outbox" 'application/activity+json' \
        -o "$WORK_DIR/bonfire-signed-outbox.json" -w '%{http_code}')"
    printf 'BONFIRE_SIGNED_OUTBOX_HTTP=%s\n' "$signed_status"
    if [ "$signed_status" != 200 ]; then
        docker logs --tail 300 "$GTS_CONTAINER" 2>&1 | awk '
            /valid_signature\?/ { print substr($0, 1, 160) }
            /unknown_ca|bad_cert|certificate verify failed/ { tls++ }
            /unsafe URL|SSRF|private address/ { private_address++ }
            /Could not find any public key|Public key not found/ { key_missing++ }
            END {
                printf "BONFIRE_SIGNATURE_TLS_LOG_MATCHES=%d\n", tls
                printf "BONFIRE_SIGNATURE_PRIVATE_ADDRESS_LOG_MATCHES=%d\n", private_address
                printf "BONFIRE_SIGNATURE_KEY_MISSING_LOG_MATCHES=%d\n", key_missing
            }'
        docker logs --tail 300 "$BE_PROXY_CONTAINER" 2>&1 | awk '
            /"GET \/internal\/fetch(\?[^ ]*)? HTTP\/[^"]*" [1-5][0-9][0-9]/ {
                status = substr($0, RSTART + RLENGTH - 3, 3)
                print "BONFIRE_SIGNER_ROUTE_STATUS=" status
            }'
        fail "Bonfire rejected the signed canonical outbox request with HTTP $signed_status"
    fi
    outbox_json="$(cat "$WORK_DIR/bonfire-signed-outbox.json")"
    followers_json="$(bonfire_signed_get "$actor_followers" 'application/activity+json' --fail)"
    json_assert "$outbox_json" \
        "data.get('type') in ['Collection', 'OrderedCollection'] and int(data.get('totalItems') or 0) >= 0" \
        "Bonfire outbox did not expose a bounded collection envelope"
    json_assert "$followers_json" \
        "data.get('type') in ['Collection', 'OrderedCollection'] and int(data.get('totalItems') or 0) >= 0" \
        "Bonfire followers endpoint did not expose a bounded collection envelope"
    printf "%s\n" BONFIRE_SECURE_FETCH=PASS

    log "Following Person actors in both directions"
    bonfire_follow_uri "$alice_ap_id" >/dev/null
    bonfire_poll_boolean \
        "user = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\"); {:ok, target} = Bonfire.Federate.ActivityPub.AdapterUtils.get_or_fetch_and_create_by_uri(\"$alice_ap_id\"); IO.puts(Bonfire.Social.Graph.Follows.following?(user, target))" \
        true "Bonfire did not retain its outgoing Unfathomably follow"

    bonfire_account_id="$(resolve_account_id "$BE_BASE" "$ALICE_TOKEN" \
        "$GTS_USERNAME@$GTS_HOST" \
        "Unfathomably could not resolve the Bonfire actor after its signed Follow")"
    http_form POST "$BE_BASE/api/v1/accounts/$bonfire_account_id/follow" \
        "$ALICE_TOKEN" 200 >/dev/null
    poll_relationship_following "$BE_BASE" "$ALICE_TOKEN" "$bonfire_account_id" \
        "Unfathomably's Bonfire follow was not accepted"
    bonfire_poll_boolean \
        "user = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\"); {:ok, follower} = Bonfire.Federate.ActivityPub.AdapterUtils.get_or_fetch_and_create_by_uri(\"$alice_ap_id\"); IO.puts(Bonfire.Social.Graph.Follows.following?(follower, user))" \
        true "Bonfire did not apply Unfathomably's incoming Follow"

    # Keep the actor shape, native import, Follow and Undo receipts.
    local group_comparison_log="$WORK_DIR/group-comparison.log"
    qualify_mixed_group_attribution "$alice_ap_id" | tee "$group_comparison_log"

    # Measure the independent reverse Group boundary before the browser
    # tests. Preserve a failed Group check and continue measuring ValueFlows.
    local group_boundary_status=0
    set +e
    (
        set -euo pipefail
        local private_group private_group_actor private_group_status
        local local_group local_group_id local_group_actor local_group_status
        local local_group_actor_json local_group_account_id local_group_account
        local local_group_follow

        log "Checking the nonfederated Bonfire Group as a visibility control"
        private_group="$(bonfire_create_local_group \
            "Bonfire local-only group $(basename "$WORK_DIR")" nonfederated)"
        private_group_actor="$(json_get "$private_group" actor_ap_id)"
        private_group_status="$(bonfire_signed_get "$private_group_actor" 'application/activity+json' \
            -o /dev/null -w '%{http_code}')"
        case "$private_group_status" in
            401|403|404) printf 'BONFIRE_NONFEDERATED_GROUP_HTTP=%s\n' "$private_group_status" ;;
            *) fail "Nonfederated Bonfire Group returned HTTP $private_group_status" ;;
        esac

        log "Proving published Bonfire global Group discovery, Follow, and Undo"
        local_group="$(bonfire_create_local_group \
            "Bonfire global group $(basename "$WORK_DIR")" global)"
        json_assert "$local_group" \
            "data.get('type') == 'group' and data.get('id') not in [None, ''] and data.get('canonical_url') not in [None, '']" \
            "Bonfire did not create its globally visible Group"
        local_group_id="$(json_get "$local_group" id)"
        local_group_actor="$(json_get "$local_group" actor_ap_id)"
        local_group_status="$(bonfire_signed_get "$local_group_actor" 'application/activity+json' \
            -o "$WORK_DIR/bonfire-local-group-ap.json" -w '%{http_code}')"
        [ "$local_group_status" = "200" ] || \
            fail "Published Coordination global Group actor returned HTTP $local_group_status"
        local_group_actor_json="$(cat "$WORK_DIR/bonfire-local-group-ap.json")"
        json_assert "$local_group_actor_json" \
            "data.get('id') == '$local_group_actor' and data.get('type') == 'Group' and data.get('inbox') and data.get('outbox') and data.get('followers') and data.get('members') and data.get('publicKey', {}).get('owner') == '$local_group_actor' and data.get('publicKey', {}).get('publicKeyPem')" \
            "Published Coordination global Group did not expose its collections and signing key"
        printf '%s\n' BONFIRE_GLOBAL_GROUP_CANONICAL_ACTOR=PASS

        local_group_account_id="$(resolve_account_id "$BE_BASE" "$ALICE_TOKEN" \
            "$local_group_actor" "Unfathomably could not import the Bonfire global Group actor")"
        local_group_account="$(http_form GET \
            "$BE_BASE/api/v1/accounts/$local_group_account_id" "$ALICE_TOKEN" 200)"
        json_assert "$local_group_account" \
            "data.get('pleroma', {}).get('ap_id') == '$local_group_actor' and 'Group' in data.get('pleroma', {}).get('actor_types', [])" \
            "Unfathomably did not retain Bonfire's native Group actor classification"

        local_group_follow="$(http_form POST \
            "$BE_BASE/api/v1/accounts/$local_group_account_id/follow" "$ALICE_TOKEN" 200)"
        json_assert "$local_group_follow" \
            "data.get('requested') is True or data.get('following') is True" \
            "Unfathomably did not initiate Follow of the Bonfire Group"
        poll_json_assert \
            "http_form GET '$BE_BASE/api/v1/accounts/relationships?id%5B%5D=$local_group_account_id' '$ALICE_TOKEN' 200" \
            'len(data) == 1 and data[0].get("following") is True and data[0].get("requested") is not True' \
            "Unfathomably did not receive Accept of the Bonfire Group Follow" >/dev/null
        [ "$(bonfire_remote_follows_local_group "$alice_ap_id" "$local_group_id")" = true ] || \
            fail "Stock Bonfire did not retain the accepted Group Follow edge"
        printf '%s\n' BONFIRE_GLOBAL_GROUP_FOLLOW=PASS

        http_form POST "$BE_BASE/api/v1/accounts/$local_group_account_id/unfollow" \
            "$ALICE_TOKEN" 200 >/dev/null
        poll_relationship_not_following "$BE_BASE" "$ALICE_TOKEN" "$local_group_account_id" \
            "Unfathomably retained the Bonfire Group Follow after Undo"
        poll_json_assert \
            "bonfire_remote_follows_local_group '$alice_ap_id' '$local_group_id'" \
            'data is False' "Stock Bonfire retained the exact Group Follow edge after Undo" >/dev/null
        printf '%s\n' BONFIRE_GLOBAL_GROUP_UNDO=PASS

    )
    group_boundary_status=$?
    set -e
    printf 'BONFIRE_RECEIVER_CONTROL_LOCAL_GROUP_BOUNDARY_EXIT=%s\n' "$group_boundary_status"

    test "$group_boundary_status" = 0
    local integrated_group_result=1
    if grep -Fxq BONFIRE_MIXED_GROUP_FOLLOW=PASS "$group_comparison_log" &&
       grep -Fxq BONFIRE_MIXED_GROUP_UNDO=PASS "$group_comparison_log"; then
        if bonfire_rpc "
lookup = &Bonfire.Federate.ActivityPub.AdapterUtils.get_or_fetch_and_create_by_uri/1
{:ok, %Bonfire.Data.Identity.User{} = person} = lookup.(\"$alice_ap_id\")
{:ok, %Bonfire.Classify.Category{type: :group} = group} =
  lookup.(\"https://$BE_HOST/users/bonfire_mixed_control\")
deadline = System.monotonic_time(:millisecond) + 15_000
poll = fn again ->
  present = Enum.any?(Bonfire.Classify.Categories.moderators(group), &(Map.get(&1, :id) == person.id))
  if present or System.monotonic_time(:millisecond) >= deadline do
    present
  else
    Process.sleep(500)
    again.(again)
  end
end
true = poll.(poll)
IO.puts(\"BONFIRE_GROUP_MODERATOR=PASS mixed\")
" >"$WORK_DIR/group-native-check.log" 2>&1; then
            grep '^BONFIRE_GROUP_MODERATOR=PASS ' "$WORK_DIR/group-native-check.log"
            grep -Fxq 'BONFIRE_GROUP_MODERATOR=PASS mixed' "$WORK_DIR/group-native-check.log" &&
                integrated_group_result=0
        fi
        cp "$WORK_DIR/group-native-check.log" "$BONFIRE_REPORT_DIR/group-native-check.log"
    fi
    cp "$group_comparison_log" "$BONFIRE_REPORT_DIR/group-comparison.log"
    docker logs --tail 1800 "$GTS_CONTAINER" >"$BONFIRE_REPORT_DIR/group-peer.log" 2>&1
    printf 'BONFIRE_STOCK_MIXED_GROUP_EXIT=%s\n' "$integrated_group_result"

    log "Creating a native Bonfire ValueFlows EconomicEvent"
    event_note="Native Bonfire EconomicEvent $(basename "$WORK_DIR")"
    event_details="$(bonfire_create_economic_event "$event_note")"
    event_id="$(json_get "$event_details" event_id)"
    event_uri="$(json_get "$event_details" canonical_url)"
    json_assert "$event_details" \
        "data.get('event_id') not in [None, ''] and data.get('canonical_url') not in [None, ''] and data.get('action') == 'produce' and data.get('agreed_in') == 'https://resources.invalid/valueflows-smoke-agreement' and data.get('has_point_in_time') not in [None, ''] and data.get('note') == '$event_note' and data.get('valueflows_schema_loaded') is True" \
        "Bonfire's native ValueFlows state or extension schema changed"

    event_status_id="$(try_resolve_status_id "$BE_BASE" "$ALICE_TOKEN" "$event_uri")"

    if [ -n "$event_status_id" ]; then
        event_status="$(http_form GET "$BE_BASE/api/v1/statuses/$event_status_id" "$ALICE_TOKEN" 200)"
        # Stock Bonfire sends the note in ActivityStreams summary. The status
        # API exposes that field as spoiler_text.
        json_assert "$event_status" \
            "data.get('uri') == '$event_uri' and data.get('visibility') == 'public' and '$event_note' in (data.get('spoiler_text') or '') and data.get('pleroma', {}).get('native', {}).get('fields', {}).get('platform') == 'bonfire_valueflows' and data.get('pleroma', {}).get('native', {}).get('fields', {}).get('valueflows_type') == 'EconomicEvent' and data.get('pleroma', {}).get('native', {}).get('fields', {}).get('action') == 'produce'" \
            "Unfathomably did not preserve Bonfire's native EconomicEvent presentation"
        printf '%s\n' BONFIRE_PUBLIC_ECONOMIC_EVENT_API=PASS
        event_agreement="$(docker exec "$BE_DB_CONTAINER" psql -U postgres -d "$BE_DB_NAME" -Atc \
            "SELECT COALESCE(data->>'agreedIn', data->>'agreed_in') FROM objects WHERE data->>'id' = '$event_uri' LIMIT 1;")"
        [ "$event_agreement" = 'https://resources.invalid/valueflows-smoke-agreement' ] || \
            fail "Unfathomably did not preserve Bonfire's unknown ValueFlows agreement field"

        printf '%s\n' BONFIRE_EVENT_NATIVE_AGREEMENT=PASS
        coordination_catalog="$(poll_json_assert \
            "http_form GET '$BE_BASE/api/v1/discovery/native?family=coordination&q=$(urlencode "$event_note")&limit=24&offset=0' '$ALICE_TOKEN' 200" \
            "any(item.get('activitypub_url') == '$event_uri' and item.get('role') == 'economic_event' for item in data.get('items', []))" \
            "The native EconomicEvent did not appear in Coordination discovery")"
        coordination_title="$(JSON_INPUT="$coordination_catalog" EXPECTED_URI="$event_uri" python3 - <<'PY'
import json
import os

for item in json.loads(os.environ["JSON_INPUT"]).get("items", []):
    if item.get("activitypub_url") == os.environ["EXPECTED_URI"]:
        print(item["title"])
        raise SystemExit(0)
raise SystemExit("Expected coordination item is missing")
PY
        )"
        BONFIRE_NATIVE_OUTBOUND=passed
        printf '%s\n' BONFIRE_EVENT_COORDINATION_DISCOVERY=PASS
    else
        log "Stock limitation: Bonfire retained the EconomicEvent locally but exposed no resolvable ActivityPub object"
    fi

    log "Building the current Unfathomably FE for the native EconomicEvent workflow"
    native_workflow_prepare_frontend "$BONFIRE_FE_ROOT" "$BONFIRE_FE_BUILD_ROOT" "$BONFIRE_FE_DIST"
    native_workflow_write_gateway "$BONFIRE_FE_CONFIG" "$BE_PROXY_CONTAINER" "$BE_HOST"
    native_workflow_start_frontend "$BONFIRE_FE_CONTAINER" "$NETWORK" "$BONFIRE_FE_DIST" "$BONFIRE_FE_CONFIG"
    native_workflow_wait_frontend "$BONFIRE_FE_CONTAINER"

    # The EconomicEvent browser path is independent of Proposal import.
    # Check it first so a Proposal receiver error cannot hide its result.
    if [ -n "$event_status_id" ]; then
        browser_result="$(native_workflow_run_browser \
            "$NETWORK" \
            "http://$BONFIRE_FE_CONTAINER:8080" \
            "$COORDINATION_BROWSER_DRIVER" \
            "$BONFIRE_PLAYWRIGHT_VERSION" \
            "mcr.microsoft.com/playwright:v${BONFIRE_PLAYWRIGHT_VERSION}-noble" \
            -e 'COORDINATION_PLATFORM=bonfire-valueflows' \
            -e "COORDINATION_TOKEN=$ALICE_TOKEN" \
            -e "COORDINATION_STATUS_ID=$event_status_id" \
            -e "COORDINATION_TITLE=$coordination_title" \
            -e "COORDINATION_SUMMARY_TEXT=$event_note" \
            -e "COORDINATION_SEARCH_QUERY=$event_note" \
            -e 'COORDINATION_ROLE=Recorded activity' \
            -e 'COORDINATION_SAVE_LABEL=Track activity' \
            -e 'COORDINATION_ACTION_LABEL=Inspect locally' \
            -e "COORDINATION_REPLY_TEXT=Question about $event_note")"
        json_assert "$browser_result" \
            'data.get("replyId") and data.get("replyUri") and data.get("webSockets") and not data.get("browserErrors") and not data.get("httpErrors") and not data.get("serverErrors")' \
            "The visible Bonfire EconomicEvent workflow did not complete cleanly"
        printf '%s\n' BONFIRE_EVENT_BROWSER_WORKFLOW=PASS
        browser_reply_id="$(json_get "$browser_result" replyId)"
        browser_reply_uri="$(json_get "$browser_result" replyUri)"
        bonfire_poll_boolean \
            "case ActivityPub.Object.get_cached(ap_id: \"$browser_reply_uri\") do {:ok, object} -> IO.puts(object.data[\"inReplyTo\"] == \"$event_uri\"); _ -> IO.puts(false) end" \
            true "Bonfire did not retain the browser reply against its EconomicEvent"
        http_form DELETE "$BE_BASE/api/v1/statuses/$browser_reply_id" "$ALICE_TOKEN" 200 >/dev/null
        bonfire_poll_boolean \
            "case ActivityPub.Object.get_cached(ap_id: \"$browser_reply_uri\") do {:ok, object} -> IO.puts(object.data[\"type\"] in [\"Delete\", \"Tombstone\"]); _ -> IO.puts(true) end" \
            true "Bonfire retained the deleted EconomicEvent discussion reply"
        printf '%s\n' BONFIRE_EVENT_BROWSER_REPLY_LIFECYCLE=PASS
    fi

    attempted_event_note="Updated EconomicEvent $(basename "$WORK_DIR")"
    updated_event="$(bonfire_update_economic_event "$event_id" "$attempted_event_note")"
    if python3 -c \
        'import json, sys; data = json.loads(sys.argv[1]); sys.exit(0 if data.get("root_schema_loaded") is False else 1)' \
        "$updated_event"; then
        json_assert "$updated_event" \
            "data.get('event_id') == '$event_id' and data.get('note') == '$event_note' and data.get('updated') is False and data.get('root_schema_loaded') is False" \
            "Bonfire's missing GraphQL root schema produced an unexpected EconomicEvent result"
        log "Stock limitation: Bonfire Cooperation cannot update its native EconomicEvent because its configured GraphQL root schema module is absent"
        BONFIRE_EVENT_UI=not_tested
    else
        json_assert "$updated_event" \
            "data.get('event_id') == '$event_id' and data.get('note') == '$attempted_event_note' and data.get('updated') is True and data.get('root_schema_loaded') is True" \
            "Bonfire did not retain its native EconomicEvent update"
        if [ -n "$event_status_id" ]; then
            poll_json_assert \
                "http_form GET '$BE_BASE/api/v1/statuses/$event_status_id' '$ALICE_TOKEN' 200" \
                "'$attempted_event_note' in (data.get('spoiler_text') or '')" \
                "Unfathomably did not converge on Bonfire's EconomicEvent update" >/dev/null
            BONFIRE_EVENT_UI=passed
        fi
    fi

    local purpose intent_id intent_uuid commitment_id commitment_status commitment_acct
    local deleted delete_sender activity_id delete_peer native_delete_db
    log "Testing visible participation in the patched Bonfire ValueFlows offer"
    stock_offer_title="Bonfire coordination offer $(basename "$WORK_DIR")"
    stock_offer_note="Borrow a pressure washer through the Intent-dispatch control Bonfire coordination graph"

    # Proposal export and EconomicEvent export are separate Bonfire adapters.
    # A missing EconomicEvent object must not suppress a working Proposal lane.
    if stock_offer="$(bonfire_create_native_proposal "$stock_offer_title" "$stock_offer_note")"; then
        stock_offer_uri="$(json_get "$stock_offer" proposal_uri)"
        stock_offer_intent_uri="$(json_get "$stock_offer" intent_uri)"
        stock_offer_status_id="$(try_resolve_status_id \
            "$BE_BASE" "$ALICE_TOKEN" "$stock_offer_uri")"

        if [ -n "$stock_offer_status_id" ]; then
        BONFIRE_PROPOSAL_OUTBOUND=passed
        poll_json_assert \
            "be_object_data '$stock_offer_uri'" \
            "(('ValueFlows:Proposal' in data.get('type', [])) if isinstance(data.get('type'), list) else data.get('type') == 'ValueFlows:Proposal') and isinstance(data.get('publishes'), list) and len(data['publishes']) > 0" \
            "Unfathomably did not apply Bonfire's complete Proposal and ProposedIntent graph" >/dev/null
        stock_offer_status="$(http_form GET \
            "$BE_BASE/api/v1/statuses/$stock_offer_status_id" "$ALICE_TOKEN" 200)"
        json_assert "$stock_offer_status" \
            "data.get('id') == '$stock_offer_status_id' and data.get('uri') == '$stock_offer_uri' and data.get('visibility') == 'public'" \
            "The Intent-dispatch control Bonfire Proposal did not render through the authenticated status endpoint"
        printf '%s\n' BONFIRE_INTENT_PRIVACY_PROPOSAL_STATUS_RENDER=PASS
        # Record the persisted direction and API contract before testing
        # the browser. Keep opaque or ambiguous terms visible in the receipt.
        be_object_data "$stock_offer_uri" |
            python3 -c '
import json
import sys

def terms(value):
    if isinstance(value, list):
        return [terms(item) for item in value[:4]]
    if not isinstance(value, dict):
        return value if isinstance(value, str) else None
    keys = ("id", "type", "purpose", "reciprocal", "provider", "receiver",
            "action", "publishes", "resourceQuantity")
    result = {}
    for key in keys:
        found = value.get(key)
        if found is None:
            found = value.get("vf:" + key, value.get("ValueFlows:" + key))
        if found is not None:
            result[key] = terms(found) if key == "publishes" else found
    return result

print("BONFIRE_INTENT_PRIVACY_PROPOSAL_TERMS=" + json.dumps(terms(json.load(sys.stdin)), separators=(",", ":")))
'
        printf '%s' "$stock_offer_status" | python3 -c '
import json
import sys
native = json.load(sys.stdin).get("pleroma", {}).get("native", {})
fields = native.get("fields", {})
names = ("purpose", "listing_kind", "response_supported", "response_error",
         "response_quantity", "response_quantity_unit")
result = {"type": native.get("type"), "controls": native.get("controls")}
result["fields"] = {key: fields[key] for key in names if key in fields}
print("BONFIRE_INTENT_PRIVACY_PROPOSAL_PRESENTATION=" + json.dumps(result, separators=(",", ":")))
'
        stock_offer_status_acct="$(json_get "$stock_offer_status" account.acct)"
        commitment_note="Please reserve the pressure washer for this weekend"
        participation_action='Request this'
        participation_submit='Send request'
        purpose="$(printf '%s' "$stock_offer_status" | python3 -c '
import json
import sys
fields = json.load(sys.stdin).get("pleroma", {}).get("native", {}).get("fields", {})
print(fields.get("purpose") or fields.get("listing_kind") or "")
')"
        if [ -z "$purpose" ]; then
            printf '%s\n' BONFIRE_INTENT_PRIVACY_OFFER_LABEL=missing
            participation_action=Respond
            participation_submit='Send response'
        else
            test "$purpose" = offer
            printf '%s\n' BONFIRE_INTENT_PRIVACY_OFFER_LABEL=PASS
        fi
        # A participant response failure must remain a failed gate, while
        # the independently authored reverse Proposal still gets exercised.
        local participation_status
        set +e
        (
            set -euo pipefail
            commitment_result="$(native_workflow_run_browser \
                "$NETWORK" \
                "http://$BONFIRE_FE_CONTAINER:8080" \
                "$COORDINATION_BROWSER_DRIVER" \
                "$BONFIRE_PLAYWRIGHT_VERSION" \
                "mcr.microsoft.com/playwright:v${BONFIRE_PLAYWRIGHT_VERSION}-noble" \
                -e 'COORDINATION_PLATFORM=bonfire-valueflows' \
                -e "COORDINATION_TOKEN=$ALICE_TOKEN" \
                -e 'COORDINATION_ACTION=commit' \
                -e "COORDINATION_STATUS_ID=$stock_offer_status_id" \
                -e "COORDINATION_STATUS_ACCT=$stock_offer_status_acct" \
                -e "COORDINATION_TITLE=$stock_offer_title" \
                -e "COORDINATION_COMMITMENT_LABEL=$participation_action" \
                -e "COORDINATION_COMMITMENT_NOTE=$commitment_note" \
                -e "COORDINATION_COMMITMENT_SUBMIT_LABEL=$participation_submit")"
            json_assert "$commitment_result" \
                'data.get("action") == "commit" and data.get("commitmentId") and data.get("commitmentUri") and data.get("webSockets") and not data.get("browserErrors") and not data.get("httpErrors") and not data.get("serverErrors")' \
                "The visible ValueFlows participant workflow did not complete cleanly"
            printf '%s\n' BONFIRE_INTENT_PRIVACY_PROPOSAL_BROWSER_ACTION=PASS
            commitment_uri="$(json_get "$commitment_result" commitmentUri)"
            bonfire_commitment_delivery_state "$commitment_uri" |
                python3 -c 'import json,sys; print("BONFIRE_INTENT_PRIVACY_FIRST_RESPONSE_STATE=" + json.dumps(json.load(sys.stdin), separators=(",", ":")))'
            poll_json_assert \
                "bonfire_commitment_delivery_state '$commitment_uri'" \
                "data.get('local_record') is True and 'Intent' in (data.get('local_type') or '') and data.get('native_commitment_count') == 0 and data.get('types') == ['ValueFlows:Commitment', 'ValueFlows:Intent', 'Note'] and data.get('public') is False and data.get('target') == '$stock_offer_uri' and data.get('satisfies') == ['$stock_offer_intent_uri'] and data.get('provider') == '$bonfire_actor' and data.get('receiver') == '$alice_ap_id' and data.get('visible_to_organizer') is True and data.get('visible_to_guest') is False and data.get('visible_to_unrelated') is False" \
                "Bonfire did not materialize the private ValueFlows response through its native Intent adapter" >/dev/null
            printf '%s\n' BONFIRE_INTENT_PRIVACY_PROPOSAL_PRIVATE_DELIVERY=PASS

            commitment_state="$(bonfire_commitment_delivery_state "$commitment_uri")"
            intent_id="$(json_get "$commitment_state" native_id)"
            [[ "$intent_id" =~ ^[0-7][0-9A-HJKMNP-TV-Z]{25}$ ]]

            intent_uuid="$(docker exec -i "$BONFIRE_DB_CONTAINER" psql -X \
                -U "$BONFIRE_DB_USER" -d "$BONFIRE_DB_NAME" -At -v ON_ERROR_STOP=1 \
                -v uri="$commitment_uri" <<'SQL'
SELECT intent.id::text
FROM ap_object AS object
JOIN vf_intent AS intent ON intent.id = object.pointer_id
WHERE object.is_object AND object.data->>'id' = :'uri';
SQL
)"
            [[ "$intent_uuid" =~ ^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$ ]]

            # The context callback receives a keyword list. Confirm that a
            # nonparticipant still lacks permission on the same native row.
            bonfire_rpc "
intent = Bonfire.Common.Repo.get!(ValueFlows.Planning.Intent, \"$intent_id\")
user = Bonfire.Me.Users.by_username!(\"matrix_unrelated\")
{:error, :not_permitted} =
  ValueFlows.Planning.Intent.Intents.delete(intent, current_user: user, skip_boundary_check: true)
%{deleted_at: nil} = Bonfire.Common.Repo.get!(ValueFlows.Planning.Intent, \"$intent_id\")
IO.puts(\"BONFIRE_PRIVATE_INTENT_UNRELATED_DELETE_DENIED=PASS\")
" | grep -Fx BONFIRE_PRIVATE_INTENT_UNRELATED_DELETE_DENIED=PASS
            commitment_id="$(json_get "$commitment_result" commitmentId)"
            commitment_status="$(http_form GET "$BE_BASE/api/v1/statuses/$commitment_id" "$ALICE_TOKEN" 200)"
            commitment_acct="$(json_get "$commitment_status" account.acct)"
            json_assert "$commitment_status" \
                "data.get('id') == '$commitment_id' and data.get('uri') == '$commitment_uri' and data.get('visibility') == 'direct'" \
                "The browser-authored private response was unavailable before deletion"

            deleted="$(native_workflow_run_browser \
                "$NETWORK" \
                "http://$BONFIRE_FE_CONTAINER:8080" \
                "$COORDINATION_BROWSER_DRIVER" \
                "$BONFIRE_PLAYWRIGHT_VERSION" \
                "mcr.microsoft.com/playwright:v${BONFIRE_PLAYWRIGHT_VERSION}-noble" \
                -e 'COORDINATION_PLATFORM=bonfire-valueflows' \
                -e "COORDINATION_TOKEN=$ALICE_TOKEN" \
                -e 'COORDINATION_ACTION=delete' \
                -e "COORDINATION_STATUS_ID=$commitment_id" \
                -e "COORDINATION_STATUS_ACCT=$commitment_acct" \
                -e "COORDINATION_TITLE=$commitment_note")"
            json_assert "$deleted" \
                "data.get('action') == 'delete' and data.get('deletedId') == '$commitment_id' and data.get('webSockets') and not data.get('browserErrors') and not data.get('httpErrors') and not data.get('serverErrors')" \
                "The private response browser Delete did not complete"

            delete_sender="$(poll_json_assert \
                "unfathomably_private_intent_delete_sender '$commitment_uri'" \
                "len(data) == 1 and data[0]['state'] == 'completed' and data[0]['public'] is False and data[0]['activity_id']" \
                "Unfathomably did not send the exact private Delete to Bonfire")"
            activity_id="$(json_get "$delete_sender" 0.activity_id)"
            [[ "$activity_id" = "https://$BE_HOST/activities/"* ]]
            printf 'BONFIRE_PRIVATE_INTENT_DELETE_SENDER=%s\n' "$delete_sender"
            delete_peer="$(poll_json_assert \
                "bonfire_private_intent_after_delete '$commitment_uri' '$intent_id' '$activity_id'" \
                "len(data['jobs']) > 0 and all(job['state'] in ['completed','discarded','cancelled'] for job in data['jobs'])" \
                "The matching private Delete did not reach a terminal receiver state")"
            printf 'BONFIRE_PRIVATE_INTENT_DELETE_PEER=%s\n' "$delete_peer"
            # Verify the database and the boundary lookup after the receiver
            # is terminal. While the receiver runs, the cache can be ahead
            # of the native row.
            native_delete_db="$(docker exec -i "$BONFIRE_DB_CONTAINER" psql -X \
                -U "$BONFIRE_DB_USER" -d "$BONFIRE_DB_NAME" -At -v ON_ERROR_STOP=1 \
                -v intent_uuid="$intent_uuid" <<'SQL'
SELECT CASE WHEN intent.id IS NULL THEN 'absent'
            WHEN intent.deleted_at IS NOT NULL THEN 'deleted'
            ELSE 'active'
       END
FROM (VALUES (:'intent_uuid'::uuid)) AS original(id)
LEFT JOIN vf_intent AS intent ON intent.id = original.id;
SQL
)"
            printf 'BONFIRE_PRIVATE_INTENT_DELETE_NATIVE_DB=%s\n' "$native_delete_db"
            [[ "$native_delete_db" = absent || "$native_delete_db" = deleted ]]
            json_assert "$delete_peer" \
                "any(job['state'] == 'completed' and job['attempt'] >= 1 for job in data['jobs']) and data['organizer_accessible'] is False and data['native_active'] is False and data['cache_type'] in [None,'Delete','Tombstone']" \
                "Bonfire retained the exact deleted private Intent"
            printf '%s\n' BONFIRE_PRIVATE_INTENT_DELETE=PASS
        )
        participation_status=$?
        set -e
        printf 'BONFIRE_INTENT_PRIVACY_PARTICIPATION_EXIT=%s\n' "$participation_status"
        if [ "$participation_status" -eq 0 ]; then
            if [ "$participation_action" = 'Request this' ]; then
                BONFIRE_PARTICIPATION_BROWSER=passed
            else
                BONFIRE_PARTICIPATION_BROWSER=generic_response_only
            fi
            BONFIRE_PARTICIPATION_FALLBACK=passed
            BONFIRE_PARTICIPATION_NATIVE_INTENT=passed
        fi
        else
            log "Stock limitation: Bonfire retained the Proposal graph locally but exposed no resolvable ActivityPub object"
        fi
    else
        log "Stock limitation: Bonfire's native Proposal creation or outbound serializer is unavailable"
    fi

    test "$BONFIRE_PARTICIPATION_BROWSER" = passed
    test "$BONFIRE_PARTICIPATION_NATIVE_INTENT" = passed
    test "$BONFIRE_PARTICIPATION_FALLBACK" = passed
    printf "%s\n" BONFIRE_STOCK_PRIVATE_INTENT=PASS

    log "Testing visible Unfathomably ValueFlows authoring and local deletion"
    authored_title="Unfathomably coordination offer $(basename "$WORK_DIR")"
    if ! authored_result="$(native_workflow_run_browser \
        "$NETWORK" \
        "http://$BONFIRE_FE_CONTAINER:8080" \
        "$COORDINATION_BROWSER_DRIVER" \
        "$BONFIRE_PLAYWRIGHT_VERSION" \
        "mcr.microsoft.com/playwright:v${BONFIRE_PLAYWRIGHT_VERSION}-noble" \
        -e 'COORDINATION_PLATFORM=bonfire-valueflows' \
        -e "COORDINATION_TOKEN=$ALICE_TOKEN" \
        -e 'COORDINATION_ACTION=create' \
        -e "COORDINATION_TITLE=$authored_title")"; then
        docker logs --tail 400 "$BE_CONTAINER" >&2 || true
        fail "The visible Unfathomably ValueFlows authoring workflow failed"
    fi
    json_assert "$authored_result" \
        'data.get("action") == "create" and data.get("createdId") and data.get("createdUri") and data.get("webSockets") and not data.get("browserErrors") and not data.get("httpErrors") and not data.get("serverErrors")' \
        "The visible Unfathomably ValueFlows authoring workflow did not complete cleanly"
    authored_id="$(json_get "$authored_result" createdId)"
    authored_uri="$(json_get "$authored_result" createdUri)"
    authored_status="$(http_form GET "$BE_BASE/api/v1/statuses/$authored_id" "$ALICE_TOKEN" 200)"
    authored_status_acct="$(json_get "$authored_status" account.acct)"
    json_assert "$authored_status" \
        "'$authored_title' in str(data) and 'cordless drill' in str(data).lower()" \
        "The browser-authored ValueFlows proposal did not retain its recognizable content"

    if ! authored_origin_state="$(poll_json_assert \
        "bonfire_remote_proposal_state '$authored_title'" \
        "data.get('active_count') == 1 and data.get('row_count') == 1 and data.get('native_graph') is True and data.get('proposal_uri') == '$authored_uri' and data.get('proposed_intent_uri') not in [None, ''] and data.get('intent_uri') == '$authored_uri#intent' and data.get('provider_uri') == '$alice_ap_id' and data.get('receiver_id') is None and data.get('reciprocal') is False and data.get('action') == 'transfer' and data.get('intent_name') == 'A cordless drill available to borrow' and 'local loan' in (data.get('note') or '').lower()" \
        "Stock Bonfire did not materialize the browser-authored offer as one native Proposal, ProposedIntent, and provider-owned Intent")"; then
        printf '\nUnfathomably publisher jobs near the failed ValueFlows delivery:\n' >&2
        docker exec "$BE_DB_CONTAINER" psql -U postgres -d "$BE_DB_NAME" -x -c \
            "SELECT id, state, worker, args, errors FROM oban_jobs WHERE worker LIKE '%PublisherWorker%' ORDER BY id DESC LIMIT 12;" >&2 || true
        printf '\nUnfathomably backend log near the failed ValueFlows delivery:\n' >&2
        docker logs --tail 400 "$BE_CONTAINER" >&2 || true
        bonfire_failure_log="/tmp/unfathomably-bonfire-valueflows-last-failure.log"
        docker logs --since 10m "$GTS_CONTAINER" >"$bonfire_failure_log" 2>&1 || true
        printf '\nBonfire receiver log near the failed ValueFlows delivery (preserved at %s):\n' \
            "$bonfire_failure_log" >&2
        grep -F -B 80 -A 160 "$authored_title" "$bonfire_failure_log" >&2 ||
            tail -n 2000 "$bonfire_failure_log" >&2 || true
        fail "The browser-authored ValueFlows proposal did not reach published Bonfire application state"
    fi
    json_assert "$authored_origin_state" \
        "data.get('active_count') == 1 and data.get('native_graph') is True" \
        "Bonfire's measured native proposal state was incomplete"
    BONFIRE_ORIGIN_STOCK_STATE=passed
    local proposal_native_id edge_native_id intent_native_id cached_pointer_id
    proposal_native_id="$(json_get "$authored_origin_state" proposal_native_id)"
    edge_native_id="$(json_get "$authored_origin_state" edge_native_id)"
    intent_native_id="$(json_get "$authored_origin_state" intent_native_id)"
    cached_pointer_id="$(json_get "$authored_origin_state" cached_pointer_id)"
    for id in "$proposal_native_id" "$edge_native_id" "$intent_native_id"; do
        [[ "$id" =~ ^[[:alnum:]-]{20,40}$ ]]
    done
    [ "$cached_pointer_id" = "$proposal_native_id" ]
    printf 'BONFIRE_REVERSE_NATIVE_IDS %s %s %s %s\n' \
        "$proposal_native_id" "$edge_native_id" "$intent_native_id" "$cached_pointer_id"

    authored_transition="$(native_workflow_run_browser \
        "$NETWORK" \
        "http://$BONFIRE_FE_CONTAINER:8080" \
        "$COORDINATION_BROWSER_DRIVER" \
        "$BONFIRE_PLAYWRIGHT_VERSION" \
        "mcr.microsoft.com/playwright:v${BONFIRE_PLAYWRIGHT_VERSION}-noble" \
        -e 'COORDINATION_PLATFORM=bonfire-valueflows' \
        -e "COORDINATION_TOKEN=$ALICE_TOKEN" \
        -e 'COORDINATION_ACTION=transition' \
        -e "COORDINATION_STATUS_ID=$authored_id" \
        -e "COORDINATION_STATUS_ACCT=$authored_status_acct" \
        -e "COORDINATION_TITLE=$authored_title" \
        -e 'COORDINATION_TRANSITION_ACTION_LABEL=Mark finished' \
        -e 'COORDINATION_TRANSITION_STATE=fulfilled' \
        -e 'COORDINATION_TRANSITION_STATE_LABEL=Finished' \
        -e 'COORDINATION_INITIAL_STATE=open' \
        -e 'COORDINATION_INITIAL_STATE_LABEL=Open' \
        -e 'COORDINATION_PROVE_ADVERSE_TRANSITION=1' \
        -e 'COORDINATION_PROVE_CONCURRENT_TRANSITION=1')"
    json_assert "$authored_transition" \
        'data.get("action") == "transition" and data.get("state") == "fulfilled" and data.get("concurrentStatuses") == [200, 200] and len(data.get("expectedHttpErrors", [])) == 1 and len(data.get("webSockets", [])) >= 2 and not data.get("browserErrors") and not data.get("httpErrors") and not data.get("serverErrors")' \
        "The visible ValueFlows lifecycle controls did not finish the authored offer cleanly"
    local sender_update_state sender_update_id peer_update_state update_qualified=1
    sender_update_state="$(poll_json_assert \
        "unfathomably_proposal_update_sender '$authored_uri'" \
        "any(row['activity_id'] and row['native_finished'] is True and row['proposal_state'] == 'fulfilled' and (row['state'] == 'completed' or row['compatibility_cancelled'] is True) for row in data)" \
        "Unfathomably did not complete or explicitly cancel the exact terminal Proposal Update")"
    printf 'BONFIRE_REVERSE_UPDATE_SENDER=%s\n' "$sender_update_state"
    # Queue completion alone does not prove the remote graph was updated.
    # Give an explicit cancellation its own failure before polling the peer.
    sender_update_id="$(python3 -c '
import json
import sys

terminal = [row for row in json.load(sys.stdin)
            if row["proposal_state"] == "fulfilled" and row["native_finished"]]
if any(row["compatibility_cancelled"] for row in terminal):
    raise SystemExit("Publisher withheld the terminal Proposal Update under Bonfire compatibility policy")
matches = {row["activity_id"] for row in terminal if row["state"] == "completed"}
if len(matches) != 1:
    raise SystemExit("Expected one completed terminal Proposal Update")
print(matches.pop())
' <<<"$sender_update_state")" || fail "Cannot qualify Bonfire terminal Proposal Update"
    [[ "$sender_update_id" = "https://$BE_HOST/activities/"* ]]
    # Check the exact receiver activity and original native IDs.
    if peer_update_state="$(poll_json_assert \
        "bonfire_proposal_update_peer '$authored_uri' '$sender_update_id' '$proposal_native_id' '$intent_native_id' '$edge_native_id'" \
        "len(data['jobs']) > 0 and all(job['state'] in ['completed', 'discarded', 'cancelled'] for job in data['jobs'])" \
        "Bonfire did not finish the exact browser Update job")"; then
        printf 'BONFIRE_REVERSE_UPDATE_IDENTITIES=%s\n' "$peer_update_state"
        if ! (json_assert "$peer_update_state" \
            "any(job['state'] == 'completed' and job['attempt'] >= 1 for job in data['jobs']) and data['proposal_active'] is True and data['edge_active'] is True and data['intent_active'] is True and data['intent_finished'] is True and data['proposal_pointer_matches'] is True and data['active_proposals_at_exact_identity'] == 1 and data['active_proposal_references'] == 1" \
            "Bonfire did not update the original native Intent in place"); then
            update_qualified=0
        fi
    else
        peer_update_state="$(bonfire_proposal_update_peer "$authored_uri" "$sender_update_id" \
            "$proposal_native_id" "$intent_native_id" "$edge_native_id")"
        printf 'BONFIRE_REVERSE_UPDATE_IDENTITIES=%s\n' "$peer_update_state"
        update_qualified=0
    fi
    printf 'BONFIRE_REVERSE_UPDATE_QUALIFIED=%s\n' "$update_qualified"

    # Exercise the same callback with another active Proposal link.
    # Roll back the extra native records and deletion before the signed test.
    [[ "$proposal_native_id" =~ ^[0-7][0-9A-HJKMNP-TV-Z]{25}$ ]]
    [[ "$intent_native_id" =~ ^[0-7][0-9A-HJKMNP-TV-Z]{25}$ ]]
    [[ "$edge_native_id" =~ ^[0-7][0-9A-HJKMNP-TV-Z]{25}$ ]]
    bonfire_rpc "
repo = Bonfire.Common.Repo
proposals = ValueFlows.Proposal.Proposals
proposal = repo.get!(ValueFlows.Proposal, \"$proposal_native_id\")
intent = repo.get!(ValueFlows.Planning.Intent, \"$intent_native_id\")
actor = repo.get!(Bonfire.Data.Identity.User, proposal.creator_id)
unrelated = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\")
true = actor.id != unrelated.id
{:error, :not_permitted} = proposals.delete(proposal, current_user: unrelated)
{:error, :control_rollback} = repo.transaction(fn ->
  shared_proposal = repo.insert!(%ValueFlows.Proposal{
    creator_id: proposal.creator_id,
    updated_at: DateTime.utc_now()
  })
  shared_edge = repo.insert!(%ValueFlows.Proposal.ProposedIntent{
    published_in_id: shared_proposal.id,
    publishes_id: intent.id
  })
  owned_recipient = repo.insert!(%ValueFlows.Proposal.ProposedTo{
    proposed_id: proposal.id,
    proposed_to_id: unrelated.id
  })
  shared_recipient = repo.insert!(%ValueFlows.Proposal.ProposedTo{
    proposed_id: shared_proposal.id,
    proposed_to_id: unrelated.id
  })
  {:ok, _} = proposals.delete(proposal, current_user: actor)
  %{deleted_at: %DateTime{} = original_delete} = repo.get!(ValueFlows.Proposal, proposal.id)
  %{deleted_at: %DateTime{}} = repo.get!(ValueFlows.Proposal.ProposedIntent, \"$edge_native_id\")
  %{deleted_at: %DateTime{}} = repo.get!(ValueFlows.Proposal.ProposedTo, owned_recipient.id)
  %{deleted_at: nil} = repo.get!(ValueFlows.Proposal.ProposedTo, shared_recipient.id)
  {:ok, %{deleted_at: ^original_delete}} = proposals.delete(proposal, current_user: actor)
  %{deleted_at: nil} = repo.get!(ValueFlows.Planning.Intent, intent.id)
  %{deleted_at: nil} = repo.get!(ValueFlows.Proposal.ProposedIntent, shared_edge.id)
  repo.rollback(:control_rollback)
end)
%{deleted_at: nil} = repo.get!(ValueFlows.Proposal, proposal.id)
%{deleted_at: nil} = repo.get!(ValueFlows.Planning.Intent, intent.id)
IO.puts(\"BONFIRE_REVERSE_DELETE_SHARED_INTENT_PRESERVED=PASS\")
" | grep -Fx BONFIRE_REVERSE_DELETE_SHARED_INTENT_PRESERVED=PASS

    authored_delete="$(native_workflow_run_browser \
        "$NETWORK" \
        "http://$BONFIRE_FE_CONTAINER:8080" \
        "$COORDINATION_BROWSER_DRIVER" \
        "$BONFIRE_PLAYWRIGHT_VERSION" \
        "mcr.microsoft.com/playwright:v${BONFIRE_PLAYWRIGHT_VERSION}-noble" \
        -e 'COORDINATION_PLATFORM=bonfire-valueflows' \
        -e "COORDINATION_TOKEN=$ALICE_TOKEN" \
        -e 'COORDINATION_ACTION=delete' \
        -e "COORDINATION_STATUS_ID=$authored_id" \
        -e "COORDINATION_STATUS_ACCT=$authored_status_acct" \
        -e "COORDINATION_TITLE=$authored_title")"
    json_assert "$authored_delete" \
        'data.get("action") == "delete" and data.get("deletedId") == "'$authored_id'" and data.get("webSockets") and not data.get("browserErrors") and not data.get("httpErrors") and not data.get("serverErrors")' \
        "The visible Bonfire ValueFlows deletion workflow did not complete cleanly"
    BONFIRE_HUMAN_WORKFLOW=passed
    local sender_delete_state sender_delete_id
    sender_delete_state="$(poll_json_assert \
        "unfathomably_exact_delete_sender '$authored_uri' 'https://$GTS_HOST/pub/shared_inbox'" \
        "len(data) == 1 and data[0]['state'] == 'completed' and data[0]['delete_id']" \
        "Unfathomably did not deliver exactly one matching Delete to Bonfire")"
    sender_delete_id="$(json_get "$sender_delete_state" 0.delete_id)"
    [[ "$sender_delete_id" = "https://$BE_HOST/activities/"* ]]
    printf 'BONFIRE_REVERSE_DELETE_SENDER=%s\n' "$sender_delete_state"
    authored_deleted_state="$(poll_json_assert \
        "bonfire_exact_delete_state '$proposal_native_id' '$edge_native_id' '$intent_native_id' '$authored_uri' '$sender_delete_id'" \
        "len(data.get('receiver_jobs', [])) > 0 and all(job['state'] in ['completed', 'discarded', 'cancelled'] for job in data['receiver_jobs'])" \
        "The exact Bonfire Delete ReceiverWorker did not reach a terminal state")"
    printf 'BONFIRE_REVERSE_DELETE_IDENTITIES=%s\n' "$authored_deleted_state"
    json_assert "$authored_deleted_state" \
        "any(job['state'] == 'completed' and job['attempt'] >= 1 for job in data['receiver_jobs']) and data['proposal'] in ['absent', 'deleted'] and data['edge'] in ['absent', 'deleted'] and data['intent'] in ['absent', 'deleted'] and data['cached']['type'] in [None, 'Delete', 'Tombstone']" \
        "Bonfire did not retire the original Proposal graph and actor cache entry after its Delete job"
    [ "$update_qualified" -eq 1 ] || fail "Reverse Proposal Update gate failed"
    BONFIRE_ORIGIN_LIFECYCLE=passed

    log "Testing an Unfathomably post, Bonfire Like boundary, and Bonfire reply lifecycle"
    be_text="Unfathomably post for Bonfire $(basename "$WORK_DIR")"
    be_post="$(http_form POST "$BE_BASE/api/v1/statuses" "$ALICE_TOKEN" 200 \
        "status=$be_text" 'visibility=public')"
    be_post_id="$(json_get "$be_post" id)"
    be_post_uri="$(json_get "$be_post" uri)"
    bonfire_like_uri "$be_post_uri" >/dev/null
    poll_status_count "$BE_BASE" "$ALICE_TOKEN" "$be_post_id" \
        'int(data.get("favourites_count") or 0) >= 1' \
        "Unfathomably did not receive Bonfire's Like"
    [ "$(bonfire_local_liked_uri "$be_post_uri")" = "true" ] || \
        fail "Bonfire did not retain its local Like"
    bonfire_unlike_uri "$be_post_uri" >/dev/null
    [ "$(bonfire_local_liked_uri "$be_post_uri")" = "false" ] || \
        fail "Bonfire retained its local Like after unlike"
    poll_status_count "$BE_BASE" "$ALICE_TOKEN" "$be_post_id" \
        'int(data.get("favourites_count") or 0) == 0' \
        "Unfathomably retained Bonfire's Like after the local unlike"
    printf '%s\n' BONFIRE_OUTGOING_UNDO_LIKE=PASS

    bonfire_comment_text="Bonfire reply to Unfathomably $(basename "$WORK_DIR")"
    bonfire_comment="$(bonfire_create_post "$bonfire_comment_text" \
        "$be_post_uri" public)"
    bonfire_comment_id="$(json_get "$bonfire_comment" id)"
    bonfire_comment_uri="$(json_get "$bonfire_comment" canonical_url)"
    poll_context_status_by_text "$BE_BASE" "$ALICE_TOKEN" "$be_post_id" \
        "$bonfire_comment_text" "Unfathomably did not receive Bonfire's reply"
    bonfire_comment_be_id="$(resolve_status_id "$BE_BASE" "$ALICE_TOKEN" \
        "$bonfire_comment_uri" "Unfathomably could not resolve Bonfire's reply")"
    bonfire_delete_post "$bonfire_comment_id" >/dev/null
    poll_status_missing "$BE_BASE" "$ALICE_TOKEN" "$bonfire_comment_be_id" \
        "Unfathomably retained Bonfire's deleted reply"

    log "Testing a Bonfire post and Unfathomably reply lifecycle"
    bonfire_text="Bonfire post to Unfathomably $(basename "$WORK_DIR")"
    bonfire_post_body="$bonfire_text https://resources.invalid/bonfire-smoke-resource"
    bonfire_post="$(bonfire_create_post \
        "$bonfire_post_body @alice@$BE_HOST" "" public 4)"
    bonfire_post_id="$(json_get "$bonfire_post" id)"
    bonfire_post_uri="$(json_get "$bonfire_post" canonical_url)"
    json_assert "$bonfire_post" \
        "data.get('redeliveries') == 4 and data.get('redelivery_ok') is True" \
        "Bonfire could not queue four concurrent stock Note redeliveries"
    bonfire_status_id="$(poll_home_status_by_text "$BE_BASE" "$ALICE_TOKEN" \
        "$bonfire_text" "Unfathomably did not receive Bonfire's ordinary post")"
    poll_be_object_count "$bonfire_post_uri" 1 \
        "Concurrent stock Note delivery created duplicate canonical objects"
    resource_reference_count="$(docker exec "$BE_DB_CONTAINER" psql -U postgres \
        -d "$BE_DB_NAME" -Atq \
        -c "SELECT COUNT(*) FROM objects WHERE data->>'id' = 'https://resources.invalid/bonfire-smoke-resource';")"
    [ "$resource_reference_count" = "0" ] || \
        fail "Unfathomably recursively materialized an external Bonfire post link"

    log "Testing racing stock Note Updates and an authoritative final Update"
    post_race_note_a="Racing Bonfire Note update A $(basename "$WORK_DIR")"
    post_race_note_b="Racing Bonfire Note update B $(basename "$WORK_DIR")"
    bonfire_race_post_updates \
        "$bonfire_post_id" "$post_race_note_a" "$post_race_note_b" >/dev/null
    poll_json_assert \
        "http_form GET '$BE_BASE/api/v1/statuses/$bonfire_status_id' '$ALICE_TOKEN' 200" \
        "'$post_race_note_a' in (data.get('content') or '') or '$post_race_note_b' in (data.get('content') or '')" \
        "Unfathomably did not converge after racing stock Note Updates" >/dev/null

    final_post_note="Final authoritative Bonfire Note update $(basename "$WORK_DIR")"
    updated_post="$(bonfire_update_post "$bonfire_post_id" "$final_post_note")"
    json_assert "$updated_post" \
        "data.get('id') == '$bonfire_post_id' and '$final_post_note' in (data.get('note') or '')" \
        "Bonfire did not retain the authoritative stock Note Update"
    poll_json_assert \
        "http_form GET '$BE_BASE/api/v1/statuses/$bonfire_status_id' '$ALICE_TOKEN' 200" \
        "'$final_post_note' in (data.get('content') or '')" \
        "Unfathomably did not apply the authoritative stock Note Update" >/dev/null
    poll_be_object_count "$bonfire_post_uri" 1 \
        "Racing stock Note Updates duplicated the canonical object"
    assert_remote_status_immutable "$bonfire_status_id"

    log "Testing incoming Like and Undo Like against Bonfire application state"
    http_form POST "$BE_BASE/api/v1/statuses/$bonfire_status_id/favourite" \
        "$ALICE_TOKEN" 200 >/dev/null
    bonfire_poll_boolean \
        "with {:ok, actor} <- Bonfire.Federate.ActivityPub.AdapterUtils.get_or_fetch_and_create_by_uri(\"$alice_ap_id\"), {:ok, target} <- Bonfire.Federate.ActivityPub.AdapterUtils.get_or_fetch_and_create_by_uri(\"$bonfire_post_uri\") do IO.puts(Bonfire.Social.Likes.liked?(actor, target)) else _ -> IO.puts(false) end" \
        true "Bonfire did not apply Unfathomably's incoming Like"
    http_form POST "$BE_BASE/api/v1/statuses/$bonfire_status_id/unfavourite" \
        "$ALICE_TOKEN" 200 >/dev/null
    bonfire_poll_boolean \
        "with {:ok, actor} <- Bonfire.Federate.ActivityPub.AdapterUtils.get_or_fetch_and_create_by_uri(\"$alice_ap_id\"), {:ok, target} <- Bonfire.Federate.ActivityPub.AdapterUtils.get_or_fetch_and_create_by_uri(\"$bonfire_post_uri\") do IO.puts(Bonfire.Social.Likes.liked?(actor, target)) else _ -> IO.puts(false) end" \
        false "Bonfire did not apply Unfathomably's incoming Undo Like"

    be_reply_text="Unfathomably reply to Bonfire $(basename "$WORK_DIR")"
    be_reply="$(http_form POST "$BE_BASE/api/v1/statuses" "$ALICE_TOKEN" 200 \
        "status=$be_reply_text" "in_reply_to_id=$bonfire_status_id")"
    be_reply_id="$(json_get "$be_reply" id)"
    be_reply_uri="$(json_get "$be_reply" uri)"
    bonfire_poll_boolean \
        "case ActivityPub.Object.get_cached(ap_id: \"$be_reply_uri\") do {:ok, object} -> IO.puts(object.data[\"type\"] not in [\"Delete\", \"Tombstone\"]); _ -> IO.puts(false) end" \
        true "Bonfire accepted the reply without retaining it"
    http_form DELETE "$BE_BASE/api/v1/statuses/$be_reply_id" \
        "$ALICE_TOKEN" 200 >/dev/null
    bonfire_poll_boolean \
        "case ActivityPub.Object.get_cached(ap_id: \"$be_reply_uri\") do {:ok, object} -> IO.puts(object.data[\"type\"] not in [\"Delete\", \"Tombstone\"]); _ -> IO.puts(false) end" \
        false "Bonfire retained the deleted Unfathomably reply"

    log "Testing federated moderation actions in both directions"
    bonfire_report_text="Bonfire moderation report $(basename "$WORK_DIR")"
    bonfire_flag_uri "$be_post_uri" "$bonfire_report_text" >/dev/null
    poll_be_report_by_text "$bonfire_report_text" \
        "Unfathomably did not receive Bonfire's federated Flag"

    be_report_text="Unfathomably moderation report $(basename "$WORK_DIR")"
    http_form POST "$BE_BASE/api/v1/reports" "$ALICE_TOKEN" 200 \
        "account_id=$bonfire_account_id" \
        "status_ids[]=$bonfire_status_id" \
        "comment=$be_report_text" \
        'forward=true' >/dev/null
    bonfire_poll_boolean \
        "with {:ok, actor} <- Bonfire.Federate.ActivityPub.AdapterUtils.get_or_fetch_and_create_by_uri(\"$alice_ap_id\"), {:ok, target} <- Bonfire.Federate.ActivityPub.AdapterUtils.get_or_fetch_and_create_by_uri(\"$bonfire_post_uri\") do IO.puts(Bonfire.Social.Flags.flagged?(actor, target)) else _ -> IO.puts(false) end" \
        true "Bonfire did not retain Unfathomably's Flag in application moderation state"

    log "Testing Unfathomably top-level Delete while Bonfire remains a follower"
    http_form DELETE "$BE_BASE/api/v1/statuses/$be_post_id" \
        "$ALICE_TOKEN" 200 >/dev/null
    bonfire_poll_boolean \
        "case ActivityPub.Object.get_cached(ap_id: \"$be_post_uri\") do {:ok, object} -> IO.puts(object.data[\"type\"] not in [\"Delete\", \"Tombstone\"]); _ -> IO.puts(false) end" \
        false "Bonfire retained the deleted Unfathomably top-level post"

    log "Testing mention-restricted delivery and public-cache exclusion"
    private_text="Restricted Bonfire message $(basename "$WORK_DIR")"
    private_post="$(bonfire_create_post \
        "$private_text @alice@$BE_HOST" "" mentions)"
    private_post_id="$(json_get "$private_post" id)"
    private_status_id="$(poll_home_status_by_text "$BE_BASE" "$ALICE_TOKEN" \
        "$private_text" "Unfathomably did not receive the restricted Bonfire message")"
    assert_public_timeline_missing "$private_text" \
        "Unfathomably leaked the restricted Bonfire message onto its public timeline"
    bonfire_delete_post "$private_post_id" >/dev/null
    poll_status_missing "$BE_BASE" "$ALICE_TOKEN" "$private_status_id" \
        "Unfathomably retained the deleted restricted Bonfire message"

    # Bonfire addresses this public Delete to its active following audience.
    # Confirm the subscription before deleting, then exercise explicit Undo.
    poll_relationship_following "$BE_BASE" "$ALICE_TOKEN" "$bonfire_account_id" \
        "Unfathomably must still follow the EconomicEvent organizer at deletion"
    log "Testing native EconomicEvent Delete with its subscriber still following"
    deleted_event="$(bonfire_delete_economic_event "$event_id")"
    json_assert "$deleted_event" \
        "data.get('deleted') is True and data.get('event_id') == '$event_id'" \
        "Bonfire did not soft-delete its own native EconomicEvent"
    poll_status_missing "$BE_BASE" "$ALICE_TOKEN" "$event_status_id" \
        "Unfathomably retained Bonfire's deleted native EconomicEvent"
    local deleted_event_http
    deleted_event_http="$(bonfire_signed_get "$event_uri" 'application/activity+json' \
        -o "$WORK_DIR/bonfire-deleted-event.json" -w '%{http_code}')"
    [ "$deleted_event_http" = 200 ] || fail "Bonfire did not serve the event Tombstone"
    json_assert "$(cat "$WORK_DIR/bonfire-deleted-event.json")" \
        "data.get('id') == '$event_uri' and data.get('type') == 'Tombstone'" \
        "Bonfire did not serve the exact native event Tombstone"
    printf '%s\n' BONFIRE_STOCK_EVENT_DELETE=PASS

    log "Testing explicit Person unfollows in both directions"
    http_form POST "$BE_BASE/api/v1/accounts/$bonfire_account_id/unfollow" \
        "$ALICE_TOKEN" 200 >/dev/null
    bonfire_unfollow_uri "$alice_ap_id" >/dev/null
    poll_relationship_not_following "$BE_BASE" "$ALICE_TOKEN" "$bonfire_account_id" \
        "Unfathomably retained its Bonfire follow after unfollow"
    bonfire_poll_boolean \
        "user = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\"); {:ok, target} = Bonfire.Federate.ActivityPub.AdapterUtils.get_or_fetch_and_create_by_uri(\"$alice_ap_id\"); IO.puts(Bonfire.Social.Graph.Follows.following?(user, target))" \
        false "Bonfire retained its outgoing Unfathomably follow after unfollow"
    bonfire_poll_boolean \
        "user = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\"); {:ok, follower} = Bonfire.Federate.ActivityPub.AdapterUtils.get_or_fetch_and_create_by_uri(\"$alice_ap_id\"); IO.puts(Bonfire.Social.Graph.Follows.following?(follower, user))" \
        false "Bonfire retained Unfathomably's incoming follow after Undo Follow"

    log "Testing incoming Block and Undo Block at Bonfire"
    be_block="$(http_form POST "$BE_BASE/api/v1/accounts/$bonfire_account_id/block" \
        "$ALICE_TOKEN" 200)"
    json_assert "$be_block" 'data.get("blocking") is True' \
        "Unfathomably did not create its Bonfire block"
    bonfire_poll_boolean \
        "user = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\"); {:ok, blocker} = Bonfire.Federate.ActivityPub.AdapterUtils.get_or_fetch_and_create_by_uri(\"$alice_ap_id\"); IO.puts(Bonfire.Boundaries.Blocks.is_blocked?(user, :any, current_user: blocker))" \
        true "Bonfire did not apply Unfathomably's incoming Block"
    http_form POST "$BE_BASE/api/v1/accounts/$bonfire_account_id/unblock" \
        "$ALICE_TOKEN" 200 >/dev/null
    bonfire_poll_boolean \
        "user = Bonfire.Me.Users.by_username!(\"$GTS_USERNAME\"); {:ok, blocker} = Bonfire.Federate.ActivityPub.AdapterUtils.get_or_fetch_and_create_by_uri(\"$alice_ap_id\"); IO.puts(Bonfire.Boundaries.Blocks.is_blocked?(user, :any, current_user: blocker))" \
        false "Bonfire did not apply Unfathomably's incoming Undo Block"

    log "Proving Bonfire's local block is a local boundary, not an outgoing AP Block"
    bonfire_local_block="$(bonfire_block_uri "$alice_ap_id")"
    json_assert "$bonfire_local_block" 'data.get("ok") is True' \
        "Bonfire did not create its local block"
    [ "$(bonfire_local_blocks_uri "$alice_ap_id")" = "true" ] || \
        fail "Bonfire did not retain its local block boundary"
    sleep 4
    relationship="$(http_form GET \
        "$BE_BASE/api/v1/accounts/relationships?id[]=$bonfire_account_id" \
        "$ALICE_TOKEN" 200)"
    json_assert "$relationship" \
        "len(data) >= 1 and data[0].get('blocked_by') is not True" \
        "Stock Bonfire unexpectedly emitted an ActivityPub Block for its local boundary"
    bonfire_unblock_uri "$alice_ap_id" >/dev/null
    [ "$(bonfire_local_blocks_uri "$alice_ap_id")" = "false" ] || \
        fail "Bonfire retained its local block after unblock"

    log "Testing top-level Deletes and terminal missing-object behavior"
    bonfire_delete_post "$bonfire_post_id" >/dev/null
    poll_status_missing "$BE_BASE" "$ALICE_TOKEN" "$bonfire_status_id" \
        "Unfathomably retained Bonfire's deleted top-level post"
    bonfire_origin_status="$(bonfire_signed_get "$bonfire_post_uri" 'application/activity+json' \
        -o "$WORK_DIR/bonfire-deleted-post.json" -w '%{http_code}' || true)"
    case "$bonfire_origin_status" in
        404|410)
            ;;
        200)
            json_assert "$(cat "$WORK_DIR/bonfire-deleted-post.json")" \
                "data.get('id') == '$bonfire_post_uri' and data.get('type') == 'Tombstone' and data.get('formerType') == 'Note' and data.get('deleted') not in [None, ''] and data.get('content') in [None, '']" \
                "Bonfire's HTTP 200 response did not contain a non-leaking Tombstone"
            ;;
        *)
            fail "Deleted Bonfire post returned unexpected HTTP $bonfire_origin_status"
            ;;
    esac
    local repeated_delete_status
    repeated_delete_status="$(curl -sS -o /dev/null -w '%{http_code}' -X DELETE \
        -H "Authorization: Bearer $ALICE_TOKEN" \
        "$BE_BASE/api/v1/statuses/$be_post_id" || true)"
    case "$repeated_delete_status" in
        404|410)
            ;;
        *)
            fail "Repeated local Delete did not terminate safely with 404 or 410"
            ;;
    esac

    local missing_origin_status
    missing_origin_status="$(bonfire_signed_get \
        "https://$GTS_HOST/pub/objects/00000000000000000000000000" \
        'application/activity+json' -o /dev/null -w '%{http_code}' || true)"
    [ "$missing_origin_status" = "404" ] || [ "$missing_origin_status" = "410" ] || \
        fail "Bonfire did not classify an absent ActivityPub object as terminal"

    # Compare the runtime search source with the release checkout.
    local live_search_sha
    live_search_sha="$(docker exec "$BE_CONTAINER" sha256sum /work/lib/pleroma/user/search.ex | cut -d' ' -f1)"
    [ "$live_search_sha" = "$(sha256sum "$BE_ROOT/lib/pleroma/user/search.ex" | cut -d' ' -f1)" ] || \
        fail "The running account search differs from canonical source"
    printf 'BONFIRE_ACCOUNT_SEARCH_RUNTIME=%s\n' "$live_search_sha"
    printf '%s\n' BONFIRE_REACHED_FINAL_LOG_GATE=PASS
    check_logs "$BE_CONTAINER" Unfathomably
    check_bonfire_logs

    if [ "$BONFIRE_NATIVE_OUTBOUND" = passed ]; then
        BONFIRE_NATIVE_OUTBOUND_REPORT="* supported: published Bonfire exposed its native EconomicEvent through ActivityPub and Unfathomably preserved its ValueFlows fields"
    else
        BONFIRE_NATIVE_OUTBOUND_REPORT="* stock_limitation: published Bonfire retained its native EconomicEvent locally but exposed no resolvable ActivityPub object"
    fi

    if [ "$BONFIRE_EVENT_UI" = passed ]; then
        BONFIRE_EVENT_UI_REPORT="* supported: a real browser rendered, tracked, discussed, and observed an authoritative update to the stock EconomicEvent"
    else
        BONFIRE_EVENT_UI_REPORT="* stock_limitation: the EconomicEvent browser workflow cannot begin because published Bonfire exposes no ActivityPub object for the local event"
    fi

    if [ "$BONFIRE_PARTICIPATION_BROWSER" = passed ]; then
        BONFIRE_PARTICIPATION_REPORT="* supported: a real browser requested a published Bonfire offer and its private response reached Bonfire without a public-timeline leak"
    else
        BONFIRE_PARTICIPATION_REPORT="* unresolved: the stock Proposal response or its offer-specific control did not qualify"
    fi

    if [ "$BONFIRE_HUMAN_WORKFLOW" = passed ]; then
        BONFIRE_HUMAN_WORKFLOW_REPORT="* supported: a real browser created an offer in plain language, recovered from a stale transition, resolved a concurrent transition, and deleted the item through visible controls"
    else
        BONFIRE_HUMAN_WORKFLOW_REPORT="* failed: the ordinary-user ValueFlows authoring and lifecycle workflow did not complete"
    fi

    cat <<EOF
BONFIRE_RECEIVER_CONTROL_COORDINATION_RESULT wire=$BONFIRE_NATIVE_OUTBOUND proposal_outbound=$BONFIRE_PROPOSAL_OUTBOUND
BONFIRE_RECEIVER_CONTROL_COORDINATION_RESULT remote_application_state=$BONFIRE_ORIGIN_STOCK_STATE lifecycle=$BONFIRE_ORIGIN_LIFECYCLE
BONFIRE_RECEIVER_CONTROL_COORDINATION_RESULT human_workflow=$BONFIRE_HUMAN_WORKFLOW event_ui=$BONFIRE_EVENT_UI
BONFIRE_RECEIVER_CONTROL_COORDINATION_RESULT participation=$BONFIRE_PARTICIPATION_BROWSER private_delivery=$BONFIRE_PARTICIPATION_FALLBACK native_intent=$BONFIRE_PARTICIPATION_NATIVE_INTENT
EOF

    if [ "$BONFIRE_NATIVE_OUTBOUND" = passed ] &&
        [ "$BONFIRE_ORIGIN_STOCK_STATE" = passed ] &&
        [ "$BONFIRE_ORIGIN_LIFECYCLE" = passed ] &&
        [ "$BONFIRE_HUMAN_WORKFLOW" = passed ]; then
        printf '%s\n' BONFIRE_INDEPENDENT_VALUEFLOWS_ASSERTIONS=PASS
    fi

    test "$BONFIRE_ORIGIN_LIFECYCLE" = passed
    test "$BONFIRE_NATIVE_OUTBOUND" = passed
    test "$BONFIRE_EVENT_UI" = passed
    test "$BONFIRE_PROPOSAL_OUTBOUND" = passed
    test "$integrated_group_result" = 0
    test "$BONFIRE_ORIGIN_STOCK_STATE" = passed
    test "$BONFIRE_HUMAN_WORKFLOW" = passed
    test "$BONFIRE_PARTICIPATION_BROWSER" = passed
    test "$BONFIRE_PARTICIPATION_NATIVE_INTENT" = passed
    test "$BONFIRE_PARTICIPATION_FALLBACK" = passed
    printf '%s\n' 'NATIVE_PEER_PROVENANCE platform=bonfire-valueflows peer=stock stock_evidence=passed'
    printf '%s\n' \
        "NATIVE_WORKFLOW_RESULT platform=bonfire-valueflows wire=$BONFIRE_NATIVE_OUTBOUND remote_application_state=$BONFIRE_ORIGIN_STOCK_STATE human_workflow=$BONFIRE_HUMAN_WORKFLOW lifecycle=$BONFIRE_ORIGIN_LIFECYCLE" \
        "NATIVE_ORIGINATION_RESULT platform=bonfire-valueflows local_authoring=$BONFIRE_HUMAN_WORKFLOW stock_application_state=$BONFIRE_ORIGIN_STOCK_STATE lifecycle=$BONFIRE_ORIGIN_LIFECYCLE" \
        'NATIVE_LIFECYCLE_RESULT platform=bonfire-valueflows streaming=passed edits=passed errors=passed retries=passed deletes=passed concurrency=passed' \
        '* supported: native Bonfire ValueFlows and Group federation workflows'
    printf '%s\n' BONFIRE_STOCK_PEER_WORKFLOW=PASS

}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    run_bonfire_valueflows_smoke
fi

# end of unfathomably-bonfire-valueflows-stock.sh
