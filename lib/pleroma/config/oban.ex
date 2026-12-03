# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably startup configuration
# File: lib/pleroma/config/oban.ex
# Purpose: Normalize queue options and initialize their runtime supervisor.
# Responsibilities: Preserve operator choices and restore required maintenance.
# Does not execute jobs, run SQL or modify persisted ConfigDB rows.

defmodule Pleroma.Config.Oban do
  alias Pleroma.Config

  require Logger

  @required_nostr_crontab [
    {"*/10 * * * *", Pleroma.Workers.NostrProfileSweepWorker},
    {"*/30 * * * *", Pleroma.Workers.NostrCommunityDiscoveryWorker}
  ]

  # ConfigDB can retain an older complete crontab after an upgrade. These
  # bounded cleanup jobs own the retention of tables introduced by this BE;
  # keep any operator-specified schedule for the same worker.
  @required_maintenance_crontab [
    {"*/5 * * * *", Pleroma.Workers.Cron.SharedRateLimitCleanupWorker},
    {"29 * * * *", Pleroma.Workers.Cron.BlockSynchronizationStateCleanupWorker}
  ]

  @doc false
  @spec with_notifier_diagnostics(keyword()) :: keyword()
  def with_notifier_diagnostics(options) do
    # Resolve Oban's engine-specific default rather than forcing PostgreSQL
    # onto PG, alternate adapters, or an operator's custom notifier.
    case Oban.Config.new(options).notifier do
      {Oban.Notifiers.Postgres, notifier_options} ->
        Keyword.put(options, :notifier, {Pleroma.Oban.Notifiers.Postgres, notifier_options})

      _other ->
        options
    end
  end

  def warn do
    Config.put(Oban, normalize(Config.get(Oban)))
  end

  @doc false
  def start_link do
    # The ConfigDB transfer child runs before Oban starts. Read its final
    # options here, rather than capturing pre-transfer values in a child spec.
    warn()

    Config.get(Oban)
    |> with_notifier_diagnostics()
    |> Oban.start_link()
  end

  @doc false
  def normalize(oban_config) do
    crontab =
      oban_config[:crontab]
      |> remove_retired_workers()
      |> ensure_required_nostr_workers()
      |> ensure_required_maintenance_workers()

    # Optional preview downloads must not compete with thread repair, cleanup
    # and ordinary background work. Preserve an explicit operator limit/pause.
    queues =
      case Keyword.get(oban_config, :queues, []) do
        configured when is_list(configured) -> Keyword.put_new(configured, :media_warming, 2)
        other -> other
      end

    oban_config
    |> Keyword.put(:crontab, crontab)
    |> Keyword.put(:queues, queues)
  end

  defp remove_retired_workers(crontab) do
    retired_workers = [
      Pleroma.Workers.Cron.StatsWorker,
      Pleroma.Workers.Cron.PurgeExpiredActivitiesWorker,
      Pleroma.Workers.Cron.ClearOauthTokenWorker
    ]

    Enum.reduce(retired_workers, crontab, fn removed_worker, acc ->
      with acc when is_list(acc) <- acc,
           setting when not is_nil(setting) <-
             Enum.find(acc, &(configured_worker(&1) == removed_worker)) do
        """
        !!!OBAN CONFIG WARNING!!!
        You are using old workers in Oban crontab settings, which were removed.
        Please, remove setting from crontab in your config file (prod.secret.exs): #{inspect(setting)}
        """
        |> Logger.warning()

        List.delete(acc, setting)
      else
        _ -> acc
      end
    end)
  end

  defp ensure_required_nostr_workers(crontab) when is_list(crontab) do
    if Config.get([Pleroma.Nostr, :enabled], false) do
      Enum.reduce(@required_nostr_crontab, crontab, fn {schedule, worker} = setting, acc ->
        if Enum.any?(acc, &(configured_worker(&1) == worker)) do
          acc
        else
          Logger.info(
            "Restored required Nostr Oban crontab worker #{inspect(worker)} at #{schedule}"
          )

          acc ++ [setting]
        end
      end)
    else
      crontab
    end
  end

  defp ensure_required_nostr_workers(crontab), do: crontab

  defp ensure_required_maintenance_workers(crontab) when is_list(crontab) do
    Enum.reduce(@required_maintenance_crontab, crontab, fn {_schedule, worker} = entry, acc ->
      if Enum.any?(acc, &(configured_worker(&1) == worker)), do: acc, else: acc ++ [entry]
    end)
  end

  defp ensure_required_maintenance_workers(crontab), do: crontab

  defp configured_worker({_schedule, worker}), do: worker
  defp configured_worker({_schedule, worker, _options}), do: worker
  defp configured_worker(_setting), do: nil
end

# end of lib/pleroma/config/oban.ex
