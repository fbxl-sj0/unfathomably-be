# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.Federator.Publisher do
  alias Pleroma.Activity
  alias Pleroma.Config
  alias Pleroma.User
  alias Pleroma.Workers.PublisherWorker

  require Logger

  @moduledoc """
  Defines the contract used by federation implementations to publish messages to
  their peers.
  """

  @doc """
  Determine whether an activity can be relayed using the federation module.
  """
  @callback is_representable?(Pleroma.Activity.t()) :: boolean()

  @doc """
  Relays an activity to a specified peer, determined by the parameters.  The
  parameters used are controlled by the federation module.
  """
  @callback publish_one(map()) ::
              {:ok, map()} | {:error, any()} | {:cancel, any()} | {:snooze, non_neg_integer()}

  @doc """
  Enqueue publishing a single activity.
  """
  @spec enqueue_one(module(), map(), keyword()) ::
          {:ok, Oban.Job.t()} | {:error, Ecto.Changeset.t() | :federation_disabled}
  def enqueue_one(module, %{} = params, worker_args \\ []) do
    with :ok <- Pleroma.Federation.ensure_enabled() do
      worker_args =
        Keyword.put_new(worker_args, :unique,
          period: 86_400,
          states: [:available, :scheduled, :executing, :retryable, :suspended, :completed],
          keys: [:module, :params]
        )

      PublisherWorker.enqueue(
        "publish_one",
        %{"module" => to_string(module), "params" => params},
        worker_args
      )
    end
  end

  @doc """
  Relays an activity to all specified peers.
  """
  @callback publish(User.t(), Activity.t()) :: :ok | {:error, any()}

  @spec publish(User.t(), Activity.t()) :: :ok | {:error, any()}
  def publish(%User{} = user, %Activity{} = activity), do: publish(user, activity, [])

  @spec publish(User.t(), Activity.t(), keyword()) :: :ok | {:error, any()}
  def publish(%User{} = user, %Activity{} = activity, options) when is_list(options) do
    if Pleroma.Federation.enabled?() do
      errors =
        Config.get([:instance, :federation_publisher_modules])
        |> Enum.reduce([], fn module, errors ->
          if module.is_representable?(activity) do
            Logger.debug("Publishing #{activity.data["id"]} using #{inspect(module)}")

            case publish_with_options(module, user, activity, options) do
              :ok -> errors
              {:ok, _result} -> errors
              {:error, reason} -> [{module, reason} | errors]
              result -> [{module, {:invalid_publish_result, result}} | errors]
            end
          else
            errors
          end
        end)

      case errors do
        [] -> :ok
        errors -> {:error, {:publisher_failures, Enum.reverse(errors)}}
      end
    else
      :ok
    end
  end

  defp publish_with_options(module, user, activity, []), do: module.publish(user, activity)

  defp publish_with_options(module, user, activity, options) do
    if function_exported?(module, :publish, 3) do
      module.publish(user, activity, options)
    else
      module.publish(user, activity)
    end
  end

  @doc """
  Gathers links used by an outgoing federation module for WebFinger output.
  """
  @callback gather_webfinger_links(User.t()) :: list()

  @spec gather_webfinger_links(User.t()) :: list()
  def gather_webfinger_links(%User{} = user) do
    if Pleroma.Federation.enabled?() do
      Config.get([:instance, :federation_publisher_modules])
      |> Enum.reduce([], fn module, links ->
        links ++ module.gather_webfinger_links(user)
      end)
    else
      []
    end
  end

  @doc """
  Gathers nodeinfo protocol names supported by the federation module.
  """
  @callback gather_nodeinfo_protocol_names() :: list()

  @spec gather_nodeinfo_protocol_names() :: list()
  def gather_nodeinfo_protocol_names do
    if Pleroma.Federation.enabled?() do
      Config.get([:instance, :federation_publisher_modules])
      |> Enum.reduce([], fn module, links ->
        links ++ module.gather_nodeinfo_protocol_names()
      end)
    else
      []
    end
  end

  @doc """
  Gathers a set of remote users given an IR envelope.
  """
  def remote_users(%User{id: user_id}, %{data: %{"to" => to} = data}) do
    cc = Map.get(data, "cc", [])

    bcc =
      data
      |> Map.get("bcc", [])
      |> List.wrap()
      |> Enum.flat_map(&expand_bcc_recipient(&1, user_id))

    # Blind-to is ordinary ActivityStreams addressing. Only bcc can contain
    # a native list owned by the sender.
    bto = List.wrap(data["bto"])

    [to, cc, bto, bcc]
    |> Enum.concat()
    |> Enum.uniq()
    |> Enum.map(&User.get_cached_by_ap_id/1)
    |> Enum.filter(fn user -> user && !user.local end)
  end

  # Pleroma lists use private ActivityPub collection IDs in bcc, but bcc is
  # also a normal ActivityStreams recipient field and may contain actor IDs.
  # Expand only a list owned by the sender; otherwise retain a non-list value
  # so direct blind-copy delivery is not silently discarded.
  defp expand_bcc_recipient(ap_id, user_id) when is_binary(ap_id) do
    case Pleroma.List.get_by_ap_id(ap_id) do
      %Pleroma.List{user_id: ^user_id} = list ->
        {:ok, following} = Pleroma.List.get_following(list)
        Enum.map(following, & &1.ap_id)

      %Pleroma.List{} ->
        []

      nil ->
        [ap_id]
    end
  end

  defp expand_bcc_recipient(_ap_id, _user_id), do: []
end
