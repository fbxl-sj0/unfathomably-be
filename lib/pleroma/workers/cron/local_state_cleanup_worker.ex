# Unfathomably backend local-state maintenance
#
# File: local_state_cleanup_worker.ex
#
# Purpose:
#
#   Reconcile bounded local records whose normal lifecycle did not finish.
#
# Responsibilities:
#
#   * remove expired OAuth tokens and stale authorization grants
#   * retire abandoned, unconfirmed local registrations
#   * restore missing delayed deletion work for expired account backups
#   * reconcile local account and reply counters from authoritative rows
#
# This file intentionally does NOT prune remote federation data, uploaded media,
# or approval-pending registrations.

defmodule Pleroma.Workers.Cron.LocalStateCleanupWorker do
  @moduledoc """
  Performs conservative local lifecycle maintenance in bounded batches.

  Normal request and worker paths remain responsible for immediate cleanup.
  This worker repairs records left behind by interrupted jobs, old deployments,
  or lost delayed work without treating active user data as disposable cache.
  """

  use Oban.Worker,
    queue: "background",
    max_attempts: 1,
    unique: [period: 86_400, states: [:available, :scheduled, :executing, :retryable]]

  import Ecto.Query

  alias Pleroma.Activity
  alias Pleroma.BookShelfEntry
  alias Pleroma.Config
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.User.Backup
  alias Pleroma.Web.OAuth.Authorization
  alias Pleroma.Web.OAuth.Token
  alias Pleroma.Workers.BackupWorker

  require Logger

  @default_oauth_batch_size 500
  @default_used_authorization_retention_hours 24
  @default_unconfirmed_account_max_age_days 30
  @default_unconfirmed_account_batch_size 20
  @default_backup_batch_size 100
  @default_account_counter_batch_size 50
  @default_reply_counter_batch_size 100

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    if enabled?() do
      results = [
        oauth: run_step(:oauth, &prune_oauth_records/0),
        registrations: run_step(:registrations, &prune_unconfirmed_accounts/0),
        backups: run_step(:backups, &reconcile_expired_backups/0),
        account_counters: run_step(:account_counters, &reconcile_local_account_counters/0),
        reply_counters: run_step(:reply_counters, &reconcile_local_reply_counters/0)
      ]

      Logger.info("Local state cleanup completed: #{inspect(results)}")
    end

    :ok
  end

  @impl Oban.Worker
  def timeout(_job), do: :timer.minutes(5)

  @doc "Removes expired access tokens and expired or already-used authorization grants."
  @spec prune_oauth_records(NaiveDateTime.t()) :: %{
          authorizations: non_neg_integer(),
          tokens: non_neg_integer()
        }
  def prune_oauth_records(now \\ NaiveDateTime.utc_now()) do
    limit = positive_config(:oauth_batch_size, @default_oauth_batch_size)

    used_before =
      NaiveDateTime.add(
        now,
        -positive_config(
          :used_authorization_retention_hours,
          @default_used_authorization_retention_hours
        ) * 3_600
      )

    tokens =
      Token
      |> where([token], token.valid_until < ^now)
      |> order_by([token], asc: token.valid_until, asc: token.id)
      |> limit(^limit)
      |> Repo.all()

    token_count = delete_tokens(tokens)

    authorization_ids =
      Authorization
      |> where(
        [authorization],
        authorization.valid_until < ^now or
          (authorization.used == true and authorization.updated_at < ^used_before)
      )
      |> order_by([authorization], asc: authorization.updated_at, asc: authorization.id)
      |> limit(^limit)
      |> select([authorization], authorization.id)
      |> Repo.all()

    authorization_count = delete_ids(Authorization, authorization_ids)

    %{tokens: token_count, authorizations: authorization_count}
  end

  @doc "Queues deletion for old registrations that never completed confirmation."
  @spec prune_unconfirmed_accounts(NaiveDateTime.t()) :: non_neg_integer()
  def prune_unconfirmed_accounts(now \\ NaiveDateTime.utc_now()) do
    batch_size =
      positive_config(
        :unconfirmed_account_batch_size,
        @default_unconfirmed_account_batch_size
      )

    cutoff =
      NaiveDateTime.add(
        now,
        -positive_config(
          :unconfirmed_account_max_age_days,
          @default_unconfirmed_account_max_age_days
        ) * 86_400
      )

    User
    |> abandoned_registration_query(cutoff)
    |> order_by([user], asc: user.inserted_at, asc: user.id)
    |> limit(^batch_size)
    |> select([user], user.id)
    |> Repo.all()
    |> Enum.count(&delete_if_still_abandoned(&1, cutoff))
  end

  @doc "Recreates delayed deletion work for account backups beyond retention."
  @spec reconcile_expired_backups(NaiveDateTime.t()) :: non_neg_integer()
  def reconcile_expired_backups(now \\ NaiveDateTime.utc_now()) do
    retention_days =
      case Config.get([Backup, :purge_after_days]) do
        days when is_integer(days) and days > 0 -> days
        _ -> 30
      end

    cutoff = NaiveDateTime.add(now, -retention_days * 86_400)

    Backup
    |> where([backup], backup.inserted_at < ^cutoff)
    |> order_by([backup], asc: backup.inserted_at, asc: backup.id)
    |> limit(^positive_config(:backup_batch_size, @default_backup_batch_size))
    |> Repo.all()
    |> Enum.count(fn backup ->
      match?({:ok, %Oban.Job{}}, BackupWorker.delete(backup))
    end)
  end

  @doc "Recomputes a rotating batch of local account counters from authoritative records."
  @spec reconcile_local_account_counters() :: non_neg_integer()
  def reconcile_local_account_counters do
    User
    |> where([user], user.local == true)
    |> order_by([user], asc: user.updated_at, asc: user.id)
    |> limit(^positive_config(:account_counter_batch_size, @default_account_counter_batch_size))
    |> Repo.all()
    |> Enum.count(&repair_account_counters/1)
  end

  @doc "Repairs cached reply counts on local objects when they drift from stored replies."
  @spec reconcile_local_reply_counters() :: non_neg_integer()
  def reconcile_local_reply_counters do
    local_object_pattern = Pleroma.Web.Endpoint.url() <> "/%"
    batch_size = positive_config(:reply_counter_batch_size, @default_reply_counter_batch_size)

    sql = """
    WITH mismatched AS MATERIALIZED (
      SELECT parent.id,
             count(reply.id)::bigint AS actual_count
      FROM objects AS parent
      LEFT JOIN objects AS reply
        ON reply.data->>'inReplyTo' = parent.data->>'id'
       AND coalesce(reply.data->>'type', '') <> 'Tombstone'
      WHERE parent.data->>'id' LIKE $1
        AND coalesce(parent.data->>'type', '') <> 'Tombstone'
      GROUP BY parent.id
      HAVING CASE
               WHEN coalesce(parent.data->>'repliesCount', '') ~ '^[0-9]+$'
                 THEN (parent.data->>'repliesCount')::bigint
               ELSE 0
             END <> count(reply.id)::bigint
      ORDER BY parent.id
      LIMIT $2
    ), repaired AS (
      UPDATE objects AS parent
      SET data = safe_jsonb_set(
        parent.data,
        '{repliesCount}',
        to_jsonb(mismatched.actual_count),
        true
      )
      FROM mismatched
      WHERE parent.id = mismatched.id
      RETURNING parent.data->>'id' AS ap_id
    )
    SELECT ap_id FROM repaired
    """

    repaired_ids =
      sql
      |> Repo.query!([local_object_pattern, batch_size])
      |> Map.fetch!(:rows)
      |> Enum.map(&hd/1)

    Enum.each(repaired_ids, &refresh_object_cache/1)
    length(repaired_ids)
  end

  defp repair_account_counters(%User{} = user) do
    with {:ok, user} <- User.update_note_count(user),
         {:ok, user} <- User.update_follower_count(user),
         {:ok, user} <- User.update_following_count(user),
         # Successful no-op recounts must advance the rotating batch too.
         {:ok, _user} <- Repo.update(Ecto.Changeset.change(user), force: true) do
      true
    else
      error ->
        Logger.warning(
          "Could not reconcile counters for local account #{user.id}: #{inspect(error)}"
        )

        false
    end
  rescue
    error ->
      Logger.warning(
        "Could not reconcile counters for local account #{user.id}: #{Exception.message(error)}"
      )

      false
  catch
    kind, reason ->
      Logger.warning(
        "Could not reconcile counters for local account #{user.id}: #{inspect({kind, reason})}"
      )

      false
  end

  defp refresh_object_cache(ap_id) when is_binary(ap_id) do
    case Object.get_by_ap_id(ap_id) do
      %Object{} = object -> Object.set_cache(object)
      _ -> :ok
    end
  end

  defp refresh_object_cache(_ap_id), do: :ok

  defp delete_tokens([]), do: 0

  defp delete_tokens(tokens) do
    token_ids = Enum.map(tokens, & &1.id)
    count = delete_ids(Token, token_ids)
    Enum.each(tokens, &Pleroma.Web.Streamer.close_streams_by_oauth_token/1)
    count
  end

  defp delete_ids(_schema, []), do: 0

  defp delete_ids(schema, ids) do
    {count, _} = schema |> where([record], record.id in ^ids) |> Repo.delete_all()
    count
  end

  defp abandoned_registration_query(query, cutoff) do
    # Candidate selection and the locked recheck must share exactly one policy.
    query
    |> where([user], user.actor_type == "Person" or is_nil(user.actor_type))
    |> where(
      [user],
      user.local == true and user.is_confirmed == false and user.is_approved == true and
        user.is_active == true and user.is_admin == false and user.is_moderator == false and
        user.note_count == 0 and user.inserted_at < ^cutoff
    )
  end

  defp delete_if_still_abandoned(user_id, cutoff) do
    case Repo.transaction(fn ->
           user =
             User
             |> abandoned_registration_query(cutoff)
             |> where([user], user.id == ^user_id)
             |> lock("FOR UPDATE")
             |> Repo.one()

           delete_locked_user(user)
         end) do
      {:ok, true} -> true
      _ -> false
    end
  end

  defp has_owned_object?(user) do
    # Postgrex's JSONB codec needs the native URI, not an encoded JSON string.
    authority = user.ap_id

    Object
    |> where(
      [o],
      fragment("?->>'actor' = ?", o.data, ^user.ap_id) or
        fragment("(?->'attributedTo') @> ?::jsonb", o.data, ^authority) or
        fragment("(?->'owner') @> ?::jsonb", o.data, ^authority)
    )
    |> Repo.exists?()
  end

  defp has_library?(user) do
    BookShelfEntry
    |> where([entry], entry.user_id == ^user.id)
    |> Repo.exists?()
  end

  defp delete_locked_user(%User{} = user) do
    has_activity? =
      Activity
      |> where([activity], activity.actor == ^user.ap_id)
      |> select([activity], 1)
      |> limit(1)
      |> Repo.exists?()

    # Quiet libraries and native resources need not have timeline activities.
    # Preserve their owner while holding the registration recheck's row lock.
    if has_activity? or has_owned_object?(user) or has_library?(user) do
      false
    else
      case User.delete(user) do
        {:ok, %Oban.Job{}} -> true
        _ -> false
      end
    end
  end

  defp delete_locked_user(_user), do: false

  defp run_step(name, operation) do
    operation.()
  rescue
    error ->
      Logger.warning("Local state cleanup step #{name} failed: #{Exception.message(error)}")
      :failed
  catch
    kind, reason ->
      Logger.warning("Local state cleanup step #{name} stopped: #{inspect({kind, reason})}")
      :failed
  end

  defp enabled? do
    Config.get([__MODULE__, :enabled], true) == true
  end

  defp positive_config(key, default) do
    case Config.get([__MODULE__, key], default) do
      value when is_integer(value) and value > 0 -> value
      _ -> default
    end
  end
end

# end of local_state_cleanup_worker.ex
