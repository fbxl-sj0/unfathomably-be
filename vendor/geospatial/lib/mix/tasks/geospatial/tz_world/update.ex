# This file is derived from Mobilizon:
# SPDX-License-Identifier: AGPL-3.0-only
# Upstream: https://framagit.org/framasoft/mobilizon/-/blob/main/lib/mix/tasks/mobilizon/tz_world/update.ex.ex

defmodule Mix.Tasks.Geospatial.TzWorld.Update do
  use Mix.Task
  alias Mix.Tasks.TzWorld.Update, as: TzWorldUpdate

  @shortdoc "Wrapper on `tz_world.update` task."

  @moduledoc """
  Changes `Logger` level to `:info` before downloading.
  Changes level back when downloads ends.

  ## Update TzWorld data

      mix geospatial.tz_world.update
  """

  @impl true
  def run(_args) do
    level = Logger.level()
    Logger.configure(level: :info)

    try do
      # The application still runs DetsWithIndexCache. tz_world 2.4 changed
      # the update task default to SpatialIndex, so keep generated data aligned.
      TzWorldUpdate.run(["--backends", "dets"])
    after
      Logger.configure(level: level)
    end
  end
end

# end of lib/mix/tasks/geospatial/tz_world/update.ex
