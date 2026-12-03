# Project: Unfathomably backend
# File: home_timeline.ex
# Purpose: Select an exact Home page using a bounded activity window when possible.
# ActivityPub owns visibility filters and the timeline controller owns rendering.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.HomeTimeline do
  @moduledoc false

  import Ecto.Query

  alias Pleroma.Activity
  alias Pleroma.Pagination
  alias Pleroma.Repo

  # Matching stored recipients one row at a time helps when the viewer's
  # address list is large. These limits bound the speculative query; the
  # ordinary query still owns sparse timelines and followed hashtag results.
  # Replica samples near 128 recipients produced empty windows, so start
  # at the larger address-list tier where full windows were observed.
  @minimum_recipients 512
  @candidate_limit 8_192
  @statement_timeout_ms 250

  def fetch(recipients, opts, build_query) do
    opts = Map.put(opts, :skip_extra_order, true)

    with true <- length(recipients) >= @minimum_recipients,
         true <- opts[:followed_hashtags] in [nil, []],
         {:ok, activities} <- fetch_window(opts, build_query) do
      activities
    else
      _ -> paginate(build_query.(Activity, :overlap), opts)
    end
  end

  defp fetch_window(opts, build_query) do
    # Select the contiguous prefix in the same cursor and order as the final
    # page. A full result proves no activity outside that prefix could come
    # first. An underfilled page makes no claim about the remaining range.
    source =
      Activity
      |> match_source_order(opts[:order])
      |> Pagination.paginate(Pagination.cast_params(opts))
      |> limit(^@candidate_limit)
      |> subquery()

    query = build_query.(source, :member)

    case bounded_query(fn -> paginate(query, opts) end) do
      activities when is_list(activities) ->
        if length(activities) == Pagination.page_limit(opts),
          do: {:ok, activities},
          else: :fallback

      :fallback ->
        :fallback
    end
  end

  defp match_source_order(query, :asc), do: order_by(query, asc: :id)
  defp match_source_order(query, :desc), do: order_by(query, desc: :id)
  defp match_source_order(query, _direction), do: query

  defp paginate(query, opts), do: Pagination.fetch_paginated(query, opts)

  defp bounded_query(fun) do
    if Repo.in_transaction?() do
      within_savepoint(fun)
    else
      {:ok, result} = Repo.transact(fn -> {:ok, within_savepoint(fun)} end)
      result
    end
  rescue
    error in Postgrex.Error ->
      if error.postgres[:code] == :query_canceled,
        do: :fallback,
        else: reraise(error, __STACKTRACE__)
  end

  defp within_savepoint(fun) do
    Repo.query!("SAVEPOINT home_timeline_window")

    try do
      # pg_settings exposes statement_timeout in milliseconds. Zero means
      # unlimited. Keep an existing tighter deadline when one is set.
      Repo.query!(
        """
        SELECT set_config('statement_timeout',
          LEAST(COALESCE(NULLIF(setting::integer, 0), $1), $1)::text, true)
        FROM pg_settings WHERE name = 'statement_timeout'
        """,
        [@statement_timeout_ms]
      )

      fun.()
    after
      # Return the caller's transaction to its original settings and recover
      # it after a statement timeout. The window only executes reads.
      Repo.query!("ROLLBACK TO SAVEPOINT home_timeline_window")
      Repo.query!("RELEASE SAVEPOINT home_timeline_window")
    end
  end
end

# end of home_timeline.ex
