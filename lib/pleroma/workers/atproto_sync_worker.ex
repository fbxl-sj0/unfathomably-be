# Unfathomably BE
# ----------------
#
# File: workers/atproto_sync_worker.ex
#
# Purpose:
#   Refresh the bounded feeds belonging to locally followed AT identities.
#
# Responsibilities:
#   - schedule one unique job for each locally relevant identity
#   - fetch only that identity's author feed through the configured AppView
#   - keep failures isolated so one PDS cannot stall other identities
#
# This file intentionally does NOT consume a relay firehose or discover global
# accounts and posts.

defmodule Pleroma.Workers.ATProtoSyncWorker do
  use Pleroma.Workers.WorkerHelper,
    queue: "atproto",
    max_attempts: 4,
    unique: [period: :infinity, states: :incomplete]

  import Ecto.Query

  alias Pleroma.ATProto
  alias Pleroma.ATProto.Bridge
  alias Pleroma.ATProto.Identity
  alias Pleroma.ATProto.Link
  alias Pleroma.ATProto.Links
  alias Pleroma.Config
  alias Pleroma.Repo
  alias Pleroma.User

  @default_auto_provision_batch_size 10

  # A rejected email or handle needs an account/configuration change, not a new
  # invite every five minutes. Keep the snoozed job so pruning cannot erase the
  # cooldown, and leave manual account linking available in the meantime.
  @provision_failure_retry_seconds 86_400

  require Logger

  @impl Oban.Worker
  def perform(%Job{args: %{"identity_id" => id}}) do
    case Repo.get(Identity, id) do
      %Identity{} = identity -> Bridge.ingest_author_feed(identity)
      nil -> {:cancel, :not_found}
    end
  end

  def perform(%Job{args: %{"provision_user_id" => id}}) do
    cond do
      not ATProto.auto_provision_local_accounts?() ->
        {:cancel, :automatic_provisioning_disabled}

      not Links.provisioning_available?() ->
        {:cancel, :provisioning_unavailable}

      true ->
        provision_active_user(Repo.get(User, id))
    end
  end

  def perform(%Job{args: args}) when args == %{} do
    if ATProto.enabled?() do
      enqueue_missing_local_accounts()

      Bridge.followed_identities()
      |> Enum.each(fn identity ->
        __MODULE__.new(%{"identity_id" => identity.id}) |> Oban.insert()
      end)
    end

    :ok
  end

  def perform(%Job{}), do: {:cancel, :bad_request}

  defp enqueue_missing_local_accounts do
    if ATProto.auto_provision_local_accounts?() and Links.provisioning_available?() do
      pending_user_ids = pending_provision_user_ids()

      User
      |> join(:left, [user], link in Link, on: link.user_id == user.id)
      |> where(
        [user, link],
        user.local == true and user.is_active == true and user.is_confirmed == true and
          user.invisible == false and user.actor_type == "Person" and
          not is_nil(user.nickname) and not is_nil(user.email) and is_nil(link.id)
      )
      |> where([user], user.id not in ^pending_user_ids)
      |> order_by([user], asc: user.id)
      |> limit(^auto_provision_batch_size())
      |> select([user], user.id)
      |> Repo.all()
      |> Enum.each(fn user_id ->
        __MODULE__.new(%{"provision_user_id" => user_id}) |> Oban.insert()
      end)
    end

    :ok
  end

  # Job JSON contains display-format Flake IDs; PostgreSQL stores user IDs as
  # UUIDs. Load the small pending provisioning set and let the User field's Ecto
  # type convert it for the exclusion query. Ignore malformed historical args
  # rather than letting one bad job stop the scheduler for every account.
  defp pending_provision_user_ids do
    id_type = User.__schema__(:type, :id)

    Oban.Job
    |> where(
      [job],
      job.worker == "Pleroma.Workers.ATProtoSyncWorker" and
        job.state in ["available", "scheduled", "executing", "retryable", "suspended"]
    )
    |> select([job], fragment("?->>'provision_user_id'", job.args))
    |> Repo.all()
    |> Enum.flat_map(fn id ->
      case Ecto.Type.cast(id_type, id) do
        {:ok, id} when is_binary(id) -> [id]
        _ -> []
      end
    end)
    |> Enum.uniq()
  end

  defp provision_active_user(
         %User{
           local: true,
           is_active: true,
           is_confirmed: true,
           invisible: false,
           actor_type: "Person",
           nickname: nickname,
           email: email
         } = user
       )
       when is_binary(nickname) and is_binary(email) do
    case Links.provision_local(user) do
      {:ok, _state} ->
        :ok

      {:error, reason} = error ->
        if permanent_provision_failure?(reason) do
          # Do not include the PDS response body, email, or credentials in logs.
          code = provision_failure_code(reason)

          Logger.warning(
            "Automatic Bluesky provisioning deferred for user #{user.id} for 24 hours: #{inspect(code)}"
          )

          {:snooze, @provision_failure_retry_seconds}
        else
          error
        end
    end
  end

  defp provision_active_user(%User{}), do: {:cancel, :inactive_or_ineligible_user}
  defp provision_active_user(nil), do: {:cancel, :not_found}

  # The stock PDS may reject an address even though local registration accepted
  # it. Expose that actionable policy mismatch, never the address or raw body.
  defp provision_failure_code(
         {:http, 400,
          %{"message" => "This email address is not supported, please use a different email."}}
       ),
       do: {:http, 400, :email_not_supported}

  defp provision_failure_code({:http, status, _body}), do: {:http, status}
  defp provision_failure_code(reason), do: reason

  defp permanent_provision_failure?(reason)
       when reason in [
              :email_required,
              :invalid_local_nickname,
              :not_local,
              :provisioning_unavailable
            ],
       do: true

  defp permanent_provision_failure?({:http, status, _body})
       when status in 400..499 and status not in [408, 429],
       do: true

  defp permanent_provision_failure?(_reason), do: false

  defp auto_provision_batch_size do
    case Config.get([ATProto, :auto_provision_batch_size], @default_auto_provision_batch_size) do
      size when is_integer(size) and size in 1..100 -> size
      _ -> @default_auto_provision_batch_size
    end
  end
end

# end of workers/atproto_sync_worker.ex
