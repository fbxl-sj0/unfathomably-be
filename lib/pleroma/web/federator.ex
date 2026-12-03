# Pleroma: A lightweight social networking server
# Copyright Â© 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: federator.ex
# Purpose: Hand accepted protocol work to durable federation workers.
# Responsibilities: Preserve verified request context and dispatch protocol jobs.
# Does not select HTTP recipients or borrow actors' signing identities.

defmodule Pleroma.Web.Federator do
  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Object.Containment
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.InboxRecipient
  alias Pleroma.Web.ActivityPub.InboxRequestContext
  alias Pleroma.Web.ActivityPub.IncomingActivity
  alias Pleroma.Web.ActivityPub.JSONSafety
  alias Pleroma.Web.ActivityPub.LogSafe
  alias Pleroma.Web.ActivityPub.Utils
  alias Pleroma.Web.Federator.Publisher
  alias Pleroma.Workers.PublisherWorker
  alias Pleroma.Workers.ReceiverWorker
  alias Pleroma.Workers.SignatureRetryWorker

  require Logger

  @behaviour Pleroma.Web.Federator.Publishing

  @doc """
  Returns `true` if the distance to target object does not exceed max configured value.
  Serves to prevent fetching of very long threads, especially useful on smaller instances.
  Addresses [memory leaks on recursive replies fetching](https://git.pleroma.social/pleroma/pleroma/issues/161).
  Applies to fetching of both ancestor (reply-to) and child (reply) objects.
  """
  # credo:disable-for-previous-line Credo.Check.Readability.MaxLineLength
  def allowed_thread_distance?(distance) do
    max_distance = Pleroma.Config.get([:instance, :federation_incoming_replies_max_depth])

    if max_distance && max_distance >= 0 do
      # Default depth is 0 (an object has zero distance from itself in its thread)
      (distance || 0) <= max_distance
    else
      true
    end
  end

  # Client API
  def incoming_failed_signature_ap_doc(%{params: params} = request) do
    if JSONSafety.storable?(params) do
      enqueue_failed_signature_ap_doc(request)
    else
      {:error, :invalid_json_value}
    end
  end

  defp enqueue_failed_signature_ap_doc(
         %{
           method: method,
           params: params,
           req_headers: req_headers,
           request_path: request_path,
           query_string: query_string
         } = request
       ) do
    args =
      request
      |> InboxRecipient.job_context()
      |> Map.merge(InboxRequestContext.job_context(request))
      |> Map.merge(%{
        "op" => "incoming_failed_signature_ap_doc",
        "method" => method,
        "req_headers" => retry_headers(req_headers),
        "params" => params,
        "request_path" => request_path,
        "query_string" => query_string,
        "timeout" => :timer.seconds(20)
      })

    args
    |> SignatureRetryWorker.new(priority: 2)
    |> Oban.insert()
  end

  def incoming_ap_doc(%{params: params} = request) do
    if JSONSafety.storable?(params) do
      do_incoming_ap_doc(request)
    else
      {:error, :invalid_json_value}
    end
  end

  def incoming_ap_doc(params) do
    if JSONSafety.storable?(params) do
      do_incoming_ap_doc(params)
    else
      {:error, :invalid_json_value}
    end
  end

  defp do_incoming_ap_doc(%{params: params, req_headers: _req_headers} = request) do
    if legacy_nostr_bridge_envelope?(params) do
      {:ok, :native_nostr_required}
    else
      ReceiverWorker.enqueue(
        "incoming_ap_doc",
        incoming_job_args(params, InboxRecipient.job_context(request)),
        priority: 2
      )
    end
  end

  defp do_incoming_ap_doc(%{"type" => "Delete"} = params) do
    if legacy_nostr_bridge_envelope?(params) do
      {:ok, :native_nostr_required}
    else
      ReceiverWorker.enqueue("incoming_ap_doc", incoming_job_args(params), priority: 3)
    end
  end

  defp do_incoming_ap_doc(params) do
    if legacy_nostr_bridge_envelope?(params) do
      {:ok, :native_nostr_required}
    else
      ReceiverWorker.enqueue("incoming_ap_doc", incoming_job_args(params))
    end
  end

  @credential_headers ~w(cookie proxy-authorization set-cookie x-access-token x-api-key x-auth-token)

  # A verified inbox request has already passed transport authentication. The
  # retry worker still needs signed headers, but must not persist credentials
  # that an unrelated client sent along with its failed signature.
  defp retry_headers(headers) when is_list(headers) do
    Enum.filter(headers, fn
      {name, value} when is_binary(name) and is_binary(value) ->
        retry_header?(name, value)

      [name, value] when is_binary(name) and is_binary(value) ->
        retry_header?(name, value)

      _ ->
        false
    end)
  end

  defp retry_header?(name, value) do
    case String.downcase(name) do
      "authorization" ->
        value
        |> String.trim_leading()
        |> String.downcase()
        |> String.starts_with?("signature ")

      name ->
        name not in @credential_headers
    end
  end

  defp legacy_nostr_bridge_envelope?(params) do
    if Pleroma.Nostr.MostrCompat.legacy_envelope?(params) do
      params
      |> Map.get("actor")
      |> Utils.get_ap_id()
      |> Pleroma.Workers.LegacyNostrUnsubscribeWorker.enqueue()

      true
    else
      false
    end
  end

  defp incoming_job_args(params, extra \\ %{}) do
    extra
    |> Map.put("params", params)
    |> Map.put("activity_key", incoming_activity_key(params))
  end

  # Some software legitimately reuses a Create ID for a later Delete. The
  # activity type therefore forms part of the job identity. BookWyrm also
  # publishes a native object and a compatibility Article under one Create ID;
  # retain one job for each embedded type while exact retransmissions still
  # collapse. Idless activities receive a deterministic content identity
  # rather than all competing for the same nil uniqueness key.
  defp incoming_activity_key(%{
         "id" => id,
         "type" => "Create",
         "object" => %{"type" => object_type}
       })
       when is_binary(id) and id != "" and is_binary(object_type) and object_type != "" do
    "Create:" <> id <> ":" <> object_type
  end

  defp incoming_activity_key(%{"id" => id, "type" => type})
       when is_binary(id) and id != "" and is_binary(type) and type != "" do
    type <> ":" <> id
  end

  defp incoming_activity_key(params) do
    digest =
      params
      |> :erlang.term_to_binary([:deterministic])
      |> then(&:crypto.hash(:sha256, &1))
      |> Base.encode16(case: :lower)

    "sha256:" <> digest
  end

  @impl true
  def publish(%{id: "pleroma:fakeid"} = activity) do
    if Pleroma.Federation.enabled?() do
      perform(:publish, activity)
    else
      {:ok, :federation_disabled}
    end
  end

  @impl true
  def publish(%Pleroma.Activity{data: %{"type" => type}} = activity) do
    if Pleroma.Federation.enabled?() do
      PublisherWorker.enqueue("publish", publish_args(activity), priority: publish_priority(type))
    else
      {:ok, :federation_disabled}
    end
  end

  @doc """
  Re-delivers a stored activity as one new, internally keyed delivery generation.

  This is reserved for a protocol lifecycle that deliberately reuses an
  activity URI. The caller must first prove that the new lifecycle is
  authorized; the delivery key only bypasses the older completed delivery and
  remains subject to the ordinary per-inbox uniqueness guard.
  """
  def redeliver(
        %Pleroma.Activity{data: %{"type" => type}} = activity,
        delivery_key
      )
      when is_binary(delivery_key) and byte_size(delivery_key) > 0 and
             byte_size(delivery_key) <= 256 do
    if Pleroma.Federation.enabled?() do
      args = Map.put(publish_args(activity), "delivery_key", delivery_key)
      PublisherWorker.enqueue("publish", args, priority: publish_priority(type))
    else
      {:ok, :federation_disabled}
    end
  end

  @doc """
  Re-enqueues a stored activity while bounding repeated recovery requests.

  This is intended for explicit recovery workflows, not ordinary federation.
  Completed jobs remain part of the uniqueness window so a fast delivery does
  not let repeated button presses immediately enqueue the same activity again.
  """
  def republish(%Pleroma.Activity{data: %{"type" => type}} = activity, period \\ 900)
      when is_integer(period) and period > 0 do
    PublisherWorker.enqueue("publish", publish_args(activity),
      priority: publish_priority(type),
      unique: [period: period, states: Oban.Job.states()]
    )
  end

  defp publish_priority("Delete"), do: 3
  defp publish_priority(_), do: 0

  defp publish_args(
         %Activity{id: activity_id, data: %{"type" => "Undo", "object" => object}} = activity
       )
       when is_map(object) do
    %{"activity_id" => activity_id, "activity_data" => activity.data}
  end

  defp publish_args(
         %Activity{
           id: activity_id,
           data: %{"type" => "Delete", "actor" => actor, "object" => object}
         } = activity
       )
       when is_binary(actor) and actor != "" and actor == object do
    # Actor cleanup may remove the stored Delete before its Oban job starts.
    # Keep only actor-level Deletes durable: allowing Create or ordinary object
    # Delete snapshots here could publish stale work after intentional removal.
    %{"activity_id" => activity_id, "activity_data" => activity.data}
  end

  defp publish_args(%Activity{data: %{"type" => "Create", "object" => object}} = activity) do
    # The object's database row can be edited before the fanout job starts.
    # Preserve this event's source data; workers still require its live row
    # and current publication grant before scheduling any delivery.
    case Object.normalize(activity, fetch: false) do
      %Object{data: %{"id" => id} = object_data} ->
        if id == Utils.get_ap_id(object) do
          %{
            "activity_id" => activity.id,
            "activity_data" => Map.put(activity.data, "object", object_data)
          }
        else
          %{"activity_id" => activity.id}
        end

      _ ->
        %{"activity_id" => activity.id}
    end
  end

  defp publish_args(%Activity{data: %{"type" => "Update", "object" => object}} = activity)
       when is_map(object) do
    %{"activity_id" => activity.id, "activity_data" => activity.data}
  end

  defp publish_args(%Activity{id: activity_id}), do: %{"activity_id" => activity_id}

  # Job Worker Callbacks

  def perform(:publish, activity), do: perform(:publish, activity, [])

  def perform(:incoming_ap_doc, params) do
    Logger.debug("Handling incoming AP activity")

    if legacy_nostr_bridge_envelope?(params) do
      {:error, {:reject, :native_nostr_required}}
    else
      perform_incoming_activity(params)
    end
  end

  @spec perform(atom(), module(), any()) :: {:ok, any()} | {:error, any()}
  def perform(:publish_one, module, params) do
    module.publish_one(params)
  end

  def perform(:publish, activity, options) when is_list(options) do
    Logger.debug(fn -> "Running publish for #{activity.data["id"]}" end)

    %User{} = actor = User.get_cached_by_ap_id(activity.data["actor"])
    Publisher.publish(actor, activity, options)
  end

  defp perform_incoming_activity(params) do
    actor =
      params
      |> Map.get("actor")
      |> Utils.get_ap_id()

    # NOTE: we use the actor ID to do the containment, this is fine because an
    # actor shouldn't be acting on objects outside their own AP server.
    with {_, :ok} <-
           {:correct_origin?, Containment.contain_origin_from_id(actor, params)},
         {_, {:ok, %User{local: false}}} <- {:actor, User.get_or_fetch_by_ap_id(actor)},
         {:ok, activity} <- IncomingActivity.handle(params),
         {:forward, :ok} <-
           {:forward, Pleroma.Web.ActivityPub.Forwarder.maybe_forward(params, activity)} do
      {:ok, activity}
    else
      {:correct_origin?, _} ->
        Logger.debug("Origin containment failure for #{params["id"]}")
        {:error, :origin_containment_failed}

      {:error, :already_present} ->
        Logger.debug("Already had #{params["id"]}")
        {:error, :already_present}

      {:actor, {:ok, %User{local: true}}} ->
        # Direct and recovered inbox jobs share this path. Local authorship
        # belongs to the local publication path even if the actor is cached.
        {:error, :origin_containment_failed}

      {:actor, e} ->
        Logger.debug(
          "Unhandled actor for #{LogSafe.activity(params)} reason=#{inspect(LogSafe.reason(e))}"
        )

        {:error, e}

      {:error, {:validate_object, reason}} = e ->
        Logger.error(
          "Incoming AP doc validation error for #{LogSafe.activity(params)} reason=#{inspect(LogSafe.reason(reason))}"
        )

        e

      {:forward, {:error, reason}} ->
        {:error, {:forward_enqueue_failed, reason}}

      e ->
        # Just drop those for now
        Logger.debug(fn ->
          "Unhandled activity #{LogSafe.activity(params)} reason=#{inspect(LogSafe.reason(e))}"
        end)

        {:error, e}
    end
  end
end

# end of federator.ex
