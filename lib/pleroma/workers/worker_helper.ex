# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: worker_helper.ex
# Purpose: Share worker defaults and the ordinary Oban enqueue contract.
# Responsibilities: Retry configuration and overridable enqueue adapters.
# Does not fetch remote data or implement worker-specific scheduling policy.

defmodule Pleroma.Workers.WorkerHelper do
  alias Pleroma.Config
  alias Pleroma.Workers.WorkerHelper

  def worker_args(queue) do
    case Config.get([:workers, :retries, queue]) do
      nil -> []
      max_attempts -> [max_attempts: max_attempts]
    end
  end

  def sidekiq_backoff(attempt, pow \\ 4, base_backoff \\ 15) do
    backoff =
      :math.pow(attempt, pow) +
        base_backoff +
        :rand.uniform(2 * base_backoff) * attempt

    trunc(backoff)
  end

  defmacro __using__(opts) do
    caller_module = __CALLER__.module
    queue = Keyword.fetch!(opts, :queue)

    worker_options =
      opts
      |> Keyword.delete(:queue)
      |> Keyword.put_new(:max_attempts, 1)
      |> Keyword.put(:queue, queue)

    quote do
      # Note: `max_attempts` is intended to be overridden in `new/2` call
      use Oban.Worker, unquote(worker_options)

      alias Oban.Job

      def enqueue(op, params, worker_args \\ []) do
        params = Map.merge(%{"op" => op}, params)
        queue_atom = String.to_atom(unquote(queue))
        worker_args = worker_args ++ WorkerHelper.worker_args(queue_atom)

        # Oban's unique insert opens its own SQL transaction. Retrying a
        # serialization error inside an already-aborted outer transaction hides
        # the original failure and cannot repair that transaction. The owning
        # activity/worker must retry the complete operation instead.
        insert_options = if Pleroma.Repo.in_transaction?(), do: [retry: false], else: []

        unquote(caller_module)
        |> apply(:new, [params, worker_args])
        |> Oban.insert(insert_options)
      end

      # Scheduling adapters may be refined without adding database work to
      # the worker's pure new/2 changeset constructor.
      defoverridable enqueue: 2, enqueue: 3
    end
  end
end

# end of worker_helper.ex
