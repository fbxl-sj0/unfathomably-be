# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.Cron.AppCleanupWorker do
  @moduledoc """
  Cleans up abandoned OAuth applications and bounds active user sessions.
  """

  use Oban.Worker, queue: "background"

  alias Pleroma.Config
  alias Pleroma.Web.OAuth.App
  alias Pleroma.Web.OAuth.Token

  @default_max_active_tokens_per_user 100

  @impl true
  def perform(_job) do
    App.remove_orphans()
    Token.prune_excess_active_tokens(max_active_tokens_per_user())
    :ok
  end

  @impl true
  def timeout(_job), do: :timer.seconds(30)

  defp max_active_tokens_per_user do
    case Config.get([:oauth2, :max_active_tokens_per_user]) do
      limit when is_integer(limit) and limit > 0 -> limit
      _ -> @default_max_active_tokens_per_user
    end
  end
end
