# Project: Unfathomably instance statistics
# File: native_projection.ex
# Purpose: Calculate exact native activity totals without a long SQL checkout.
# Responsibilities: Origin policy, indexed bounded pages and complete-result aggregation.
# Does not cache results, schedule refreshes or publish protocol activities.

defmodule Pleroma.Stats.NativeProjection do
  @moduledoc false

  alias Pleroma.Repo

  # This bounds work per checkout, not the number of posts counted. Each actor
  # is scanned to a fixed upper ID, so continuous posting cannot extend a run.
  @page_size 64
  @refresh_budget :timer.minutes(10)
  @query_timeout :timer.seconds(5)
  @accounts_query """
  WITH native_ids AS (
    SELECT id FROM users WHERE local = true
    EXCEPT SELECT user_id FROM nostr_entities WHERE kind IN ('mirror_profile', 'mirror_group')
    EXCEPT SELECT user_id FROM atproto_identities
    EXCEPT SELECT user_id FROM diaspora_entities
  )
  SELECT account.ap_id, account.inserted_at, account.actor_type,
         account.is_active, account.is_discoverable, account.invisible
  FROM native_ids AS native
  JOIN LATERAL (
    SELECT ap_id, inserted_at, actor_type, is_active, is_discoverable, invisible
    FROM users
    WHERE id = native.id AND nickname IS NOT NULL AND nickname NOT LIKE 'internal.%'
    OFFSET 0
  ) AS account ON true
  """
  @bounds_query """
  SELECT timezone('UTC', now() - interval '1 day'),
         timezone('UTC', now() - interval '7 days'),
         timezone('UTC', now() - interval '1 month'),
         timezone('UTC', now() - interval '6 months'),
         date_trunc('week', timezone('UTC', now()))
  """
  @upper_query """
  SELECT id FROM activities
  WHERE actor = $1 AND data->>'type' = 'Create'
  ORDER BY id DESC NULLS LAST LIMIT 1
  """
  @page_prefix """
  SELECT activity.id, activity.inserted_at,
         coalesce(nullif(object.data->>'inReplyTo', ''),
                  nullif(activity.data #>> '{object,inReplyTo}', '')), activity.local
  FROM (
    SELECT id, inserted_at, data, local FROM activities
    WHERE actor = $1 AND data->>'type' = 'Create' AND id <= $2
  """
  @page_suffix """
  ) AS activity
  LEFT JOIN objects AS object ON activity.local = true
    AND object.data->>'id' = associated_object_id(activity.data)
  ORDER BY activity.id
  """
  @first_page @page_prefix <> " ORDER BY id ASC NULLS FIRST LIMIT $3\n" <> @page_suffix
  @next_page @page_prefix <> " AND id > $3 ORDER BY id ASC NULLS FIRST LIMIT $4\n" <> @page_suffix
  @active_keys [
    :users_active_day,
    :users_active_week,
    :users_active_month,
    :users_active_half_year
  ]

  def calculate do
    deadline = System.monotonic_time(:millisecond) + @refresh_budget

    with {:ok, %{rows: accounts}} <- query(@accounts_query),
         {:ok, %{rows: [[day, week, month, half_year, current_week]]}} <- query(@bounds_query) do
      bounds = [day, week, month, half_year]

      initial = %{
        posts: 0,
        comments: 0,
        communities: 0,
        users_active_day: 0,
        users_active_week: 0,
        users_active_month: 0,
        users_active_half_year: 0,
        published_at: nil,
        weekly_activity: empty_weeks(current_week)
      }

      result =
        Enum.reduce_while(accounts, {:ok, initial}, fn account, {:ok, stats} ->
          case scan_account(account, stats, bounds, deadline) do
            {:ok, updated} -> {:cont, {:ok, updated}}
            {:error, _} = error -> {:halt, error}
          end
        end)

      case result do
        {:ok, stats} -> {:ok, Map.update!(stats, :weekly_activity, &render_weeks/1)}
        error -> error
      end
    end
  end

  # Weekly totals travel with the same complete scan, never a second broad
  # aggregate. Missing weeks remain explicit zeroes; login history is not kept.
  defp empty_weeks(current_week) do
    # Postgrex preserves SQL microsecond precision, even for exact midnight.
    # Map keys must also match dates constructed by NaiveDateTime.new!/2.
    current_week = NaiveDateTime.truncate(current_week, :second)

    Map.new(0..11, fn offset ->
      {NaiveDateTime.add(current_week, -offset * 7 * 86_400), %{statuses: 0, registrations: 0}}
    end)
  end

  defp add_week(stats, nil, _key), do: stats

  defp add_week(stats, inserted_at, key) do
    week = inserted_at |> NaiveDateTime.to_date() |> Date.beginning_of_week()
    week = NaiveDateTime.new!(week, ~T[00:00:00])

    if Map.has_key?(stats.weekly_activity, week) do
      update_in(stats, [:weekly_activity, week, key], &(&1 + 1))
    else
      stats
    end
  end

  defp render_weeks(weeks) do
    weeks
    |> Enum.sort_by(fn {week, _totals} -> week end, {:desc, NaiveDateTime})
    |> Enum.map(fn {week, totals} ->
      %{
        week:
          week |> DateTime.from_naive!("Etc/UTC") |> DateTime.to_unix() |> Integer.to_string(),
        statuses: Integer.to_string(totals.statuses),
        registrations: Integer.to_string(totals.registrations),
        logins: "0"
      }
    end)
  end

  defp scan_account(
         [actor, created, type, active, discoverable, invisible],
         stats,
         bounds,
         deadline
       ) do
    visible = invisible == false
    community = visible and type == "Group" and active == true and discoverable == true
    published = if visible, do: earliest(stats.published_at, created), else: stats.published_at

    stats = %{
      stats
      | communities: stats.communities + if(community, do: 1, else: 0),
        published_at: published
    }

    stats =
      if visible and type == "Person", do: add_week(stats, created, :registrations), else: stats

    with :ok <- within_budget(deadline),
         {:ok, %{rows: upper}} <- query(@upper_query, [actor]) do
      case upper do
        [] -> {:ok, stats}
        [[id]] -> scan_pages(actor, id, nil, stats, nil, bounds, deadline)
      end
    end
  end

  defp scan_pages(actor, upper, cursor, stats, latest, bounds, deadline, page_size \\ @page_size) do
    {sql, parameters} =
      if is_nil(cursor),
        do: {@first_page, [actor, upper, page_size]},
        else: {@next_page, [actor, upper, cursor, page_size]}

    with :ok <- within_budget(deadline) do
      case query(sql, parameters) do
        {:ok, %{rows: []}} ->
          updated =
            Enum.zip(@active_keys, bounds)
            |> Enum.reduce(stats, fn {key, bound}, acc ->
              if not is_nil(latest) and NaiveDateTime.compare(latest, bound) != :lt,
                do: Map.update!(acc, key, &(&1 + 1)),
                else: acc
            end)

          {:ok, updated}

        {:ok, %{rows: rows}} ->
          [next_cursor, _, _, _] = List.last(rows)

          if length(rows) <= page_size and is_binary(next_cursor) and
               (is_nil(cursor) or next_cursor > cursor) do
            {updated, latest} =
              Enum.reduce(rows, {stats, latest}, &count_row/2)

            scan_pages(actor, upper, next_cursor, updated, latest, bounds, deadline, page_size)
          else
            {:error, :nonadvancing_statistics_cursor}
          end

        {:error, error} = failed ->
          if page_size > 1 and statement_timeout?(error) do
            # Keep the same cursor and ceiling. A cancelled statement yielded
            # no accepted rows; retrying a smaller page cannot lose or double
            # count anything. Never retry explicit administrative cancellation.
            scan_pages(
              actor,
              upper,
              cursor,
              stats,
              latest,
              bounds,
              deadline,
              max(div(page_size, 2), 1)
            )
          else
            failed
          end
      end
    end
  end

  defp statement_timeout?(%Postgrex.Error{postgres: %{code: :query_canceled, message: message}})
       when is_binary(message), do: String.contains?(message, "statement timeout")

  defp statement_timeout?(_error), do: false

  # Locality is checked after the indexed page, not before its LIMIT. Otherwise
  # PostgreSQL can scan/sort a broad local-activity bitmap for every cursor.
  # Nonlocal rows still advance the cursor but never affect counts or activity.
  defp count_row([_id, inserted_at, reply, true], {stats, latest}) do
    key = if is_nil(reply), do: :posts, else: :comments
    stats = stats |> Map.update!(key, &(&1 + 1)) |> add_week(inserted_at, :statuses)
    {stats, newest(latest, inserted_at)}
  end

  defp count_row([_id, _inserted_at, _reply, _local], state), do: state

  defp query(sql, parameters \\ []) do
    # SET LOCAL is scoped to this short read transaction. PostgreSQL cancels
    # first, before the client/checkout deadline, and no setting leaks to a pool
    # borrower. Never hold a transaction open across pages or network work.
    Repo.transaction(
      fn ->
        with {:ok, _} <-
               Repo.query("SELECT set_config('statement_timeout', '4000', true)", [],
                 timeout: @query_timeout
               ),
             {:ok, result} <- Repo.query(sql, parameters, timeout: @query_timeout) do
          result
        else
          {:error, error} -> Repo.rollback(error)
        end
      end,
      timeout: @query_timeout + 1_000
    )
  end

  defp within_budget(deadline) do
    if System.monotonic_time(:millisecond) < deadline,
      do: :ok,
      else: {:error, :statistics_refresh_budget_exceeded}
  end

  defp earliest(nil, date), do: date
  defp earliest(date, nil), do: date

  defp earliest(left, right),
    do: if(NaiveDateTime.compare(left, right) == :gt, do: right, else: left)

  defp newest(nil, date), do: date
  defp newest(date, nil), do: date

  defp newest(left, right),
    do: if(NaiveDateTime.compare(left, right) == :lt, do: right, else: left)
end

# end of native_projection.ex
