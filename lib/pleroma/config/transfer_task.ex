# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
#
# File: transfer_task.ex
# Purpose: Load persisted runtime configuration and apply necessary restarts.
# Responsibilities: Config merging and pool-aware test connection release.
# Does not require every test deployment to use a SQL Sandbox pool.

defmodule Pleroma.Config.TransferTask do
  use Task

  alias Pleroma.Config
  alias Pleroma.ConfigDB
  alias Pleroma.Repo

  require Logger

  @type env() :: :test | :benchmark | :dev | :prod

  defp reboot_time_keys,
    do: [
      {:pleroma, :hackney_pools},
      {:pleroma, Oban},
      {:pleroma, :rate_limit},
      {:pleroma, :markup},
      {:pleroma, :streamer},
      {:pleroma, :pools},
      {:pleroma, :connections_pool}
    ]

  defp reboot_time_subkeys,
    do: [
      {:pleroma, Pleroma.Captcha, [:seconds_valid]},
      {:pleroma, Pleroma.Upload, [:proxy_remote]},
      {:pleroma, :instance, [:upload_limit]},
      {:pleroma, :gopher, [:enabled]}
    ]

  def start_link(restart_pleroma? \\ true) do
    load_and_update_env([], restart_pleroma?)

    if Repo.config()[:pool] == Ecto.Adapters.SQL.Sandbox,
      do: Ecto.Adapters.SQL.Sandbox.checkin(Repo)

    :ignore
  end

  @spec load_and_update_env([ConfigDB.t()], boolean()) :: :ok
  def load_and_update_env(deleted_settings \\ [], restart_pleroma? \\ true) do
    with {_, true} <- {:configurable, Config.get(:configurable_from_database)} do
      # We need to restart applications for loaded settings take effect

      settings =
        (Repo.all(ConfigDB) ++ deleted_settings)
        |> Enum.map(&merge_with_default/1)

      started_applications = Application.started_applications()

      # Prometheus and Postgrex are deliberately not restarted here. They are shared
      # infrastructure for telemetry and database access, and stopping them during
      # config transfer can destabilize the running node.
      reject = [nil, :prometheus, :postgrex]

      reject =
        if Config.get(:env) == :test do
          [:oban, :http, :not_real | reject]
        else
          reject
        end

      reject =
        if restart_pleroma? do
          reject
        else
          [:pleroma | reject]
        end

      settings
      |> Enum.map(&update/1)
      |> Enum.uniq()
      |> Enum.reject(&(&1 in reject))
      |> maybe_set_pleroma_last()
      |> Enum.each(&restart(started_applications, &1, Config.get(:env)))

      :ok
    else
      {:configurable, false} -> Restarter.Pleroma.rebooted()
    end
  end

  defp maybe_set_pleroma_last(apps) do
    # to be ensured that pleroma will be restarted last
    if :pleroma in apps do
      apps
      |> List.delete(:pleroma)
      |> List.insert_at(-1, :pleroma)
    else
      Restarter.Pleroma.rebooted()
      apps
    end
  end

  defp merge_with_default(%{group: group, key: key, value: value} = setting) do
    default = Config.Holder.default_config(group, key)

    merged =
      cond do
        Ecto.get_meta(setting, :state) == :deleted -> default
        can_be_merged?(default, value) -> ConfigDB.merge_group(group, key, default, value)
        true -> value
      end

    {group, key, value, merged}
  end

  defp update({group, key, value, merged}) do
    try do
      # Compare the effective queue configuration. Replaying an older saved
      # list must preserve required maintenance without repeatedly restarting
      # the application just because those defaults are absent from ConfigDB.
      merged =
        if group == :pleroma and key == Oban and is_list(merged),
          do: Pleroma.Config.Oban.normalize(merged),
          else: merged

      desired = if is_nil(merged), do: :error, else: {:ok, merged}

      # Replaying ConfigDB also repairs drift. Only an actual environment
      # transition needs an application restart; a saved no-op must not restart
      # unrelated applications merely because their settings were enumerated.
      if Application.fetch_env(group, key) != desired do
        :ok = update_env(group, key, merged)
        if group != :pleroma or pleroma_need_restart?(group, key, value), do: group
      end
    rescue
      error ->
        error_msg =
          "updating env causes error, group: #{inspect(group)}, key: #{inspect(key)}, error_type: #{inspect(error.__struct__)}"

        # Exception messages can repeat the complete value passed to an API.
        # Retain the setting identity and failure class, never the payload or
        # exception message, even for settings not labelled as secrets.

        Logger.warning(error_msg)

        nil
    end
  end

  defp update_env(group, key, nil), do: Application.delete_env(group, key)
  defp update_env(group, key, value), do: Application.put_env(group, key, value)

  @spec pleroma_need_restart?(atom(), atom(), any()) :: boolean()
  def pleroma_need_restart?(group, key, value) do
    group_and_key_need_reboot?(group, key) or group_and_subkey_need_reboot?(group, key, value)
  end

  defp group_and_key_need_reboot?(group, key) do
    Enum.any?(reboot_time_keys(), fn {g, k} -> g == group and k == key end)
  end

  defp group_and_subkey_need_reboot?(group, key, value) do
    Keyword.keyword?(value) and
      Enum.any?(reboot_time_subkeys(), fn {g, k, subkeys} ->
        g == group and k == key and
          Enum.any?(Keyword.keys(value), &(&1 in subkeys))
      end)
  end

  defp restart(_, :pleroma, env), do: Restarter.Pleroma.restart_after_boot(env)

  defp restart(started_applications, app, _) do
    with {^app, _, _} <- List.keyfind(started_applications, app, 0),
         :ok <- Application.stop(app),
         :ok <- Application.start(app) do
      :ok
    else
      nil ->
        Logger.warning("#{app} is not started.")

      error ->
        log_restart_failure(app, error)
        error
    end
  rescue
    error ->
      log_restart_failure(app, error)
      {:error, :application_restart_failed}
  end

  defp log_restart_failure(app, error) do
    # Application callbacks can embed their configuration in error tuples.
    # The stable failure category is useful; arbitrary payloads are not safe.
    type =
      case error do
        %{__struct__: module} when is_atom(module) -> module
        {:error, {kind, _payload}} when is_atom(kind) -> kind
        {:error, kind} when is_atom(kind) -> kind
        _ -> :unexpected_result
      end

    Logger.warning(
      "Could not restart configured application #{inspect(app)}, error_type: #{inspect(type)}"
    )
  end

  defp can_be_merged?(val1, val2) when is_list(val1) and is_list(val2) do
    Keyword.keyword?(val1) and Keyword.keyword?(val2)
  end

  defp can_be_merged?(_val1, _val2), do: false
end

# end of transfer_task.ex
