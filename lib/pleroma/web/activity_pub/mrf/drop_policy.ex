# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.MRF.DropPolicy do
  alias Pleroma.Web.ActivityPub.LogSafe

  require Logger
  @moduledoc "Drop every activity and log only its identity"
  @behaviour Pleroma.Web.ActivityPub.MRF.Policy

  @impl true
  def filter(activity) do
    Logger.debug("REJECTING ActivityPub #{LogSafe.activity(activity)}")
    {:reject, activity}
  end

  @impl true
  def describe, do: {:ok, %{}}
end
