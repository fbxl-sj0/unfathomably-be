# Project: Unfathomably ActivityPub federation
# File: publisher.ex
# Purpose: Prepare and schedule outbound ActivityPub inbox deliveries.
# Responsibilities: Recipient selection, signed delivery, and enqueue outcomes.
# This file does not authorize local actions or receive remote activities.
#
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# credo:disable-for-this-file Credo.Check.Readability.PredicateFunctionNames

defmodule Pleroma.Web.ActivityPub.Publisher do
  alias Pleroma.Activity
  alias Pleroma.Config
  alias Pleroma.Constants
  alias Pleroma.Delivery
  alias Pleroma.Helpers.UriHelper
  alias Pleroma.HTTP.RemoteDocument, as: HTTP
  alias Pleroma.HTTP.DocumentBudget
  alias Pleroma.HTTP.SignatureNegotiation
  alias Pleroma.Instances
  alias Pleroma.Instances.Instance
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.BlindRecipients
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Outbound
  alias Pleroma.Web.ActivityPub.FollowersSynchronization
  alias Pleroma.Web.ActivityPub.Marketplace
  alias Pleroma.Web.ActivityPub.MRF
  alias Pleroma.Web.ActivityPub.MRF.QuoteToLinkTagPolicy
  alias Pleroma.Web.ActivityPub.Relay
  alias Pleroma.Web.ActivityPub.Transmogrifier

  require Pleroma.Constants

  import Pleroma.Web.ActivityPub.Visibility

  @behaviour Pleroma.Web.Federator.Publisher

  require Logger

  @moduledoc """
  ActivityPub outgoing federation module.
  """

  @terminal_delivery_statuses %{
    301 => :moved_permanently,
    308 => :permanent_redirect,
    400 => :bad_request,
    401 => :unauthorized,
    403 => :forbidden,
    404 => :not_found,
    405 => :method_not_allowed,
    406 => :not_acceptable,
    410 => :gone,
    422 => :unprocessable_content,
    501 => :not_implemented
  }

  # HTTP signatures bind the destination host and request path. Inbox
  # redirects must therefore be resolved through a refreshed actor document,
  # not followed as an ordinary HTTP redirect with stale request semantics.
  @delivery_http_options [
    redirect_middleware: nil,
    public_only: true,
    adapter: [follow_redirect: false, force_redirect: false]
  ]

  @delivery_error_body_limit 2_048

  @doc """
  Determine if an activity can be represented by running it through Transmogrifier.
  """
  def is_representable?(%Activity{} = activity) do
    match?({:ok, _data}, Transmogrifier.prepare_outgoing(activity.data))
  end

  @doc """
  Publish a single message to a peer.  Takes a struct with the following
  parameters set:

  * `inbox`: the inbox to publish to
  * `json`: the JSON message body representing the ActivityPub message
  * `actor`: the actor which is signing the message
  * `id`: the ActivityStreams URI of the message
  """
  def publish_one(%{json: json, actor: %User{}, id: id}) when not is_binary(json) do
    Logger.metadata(activity: UriHelper.log_safe_url(id))
    Logger.debug("Publisher rejected malformed JSON body")
    {:cancel, :bad_request}
  end

  def publish_one(%{actor: %User{local: false}, id: id}) do
    Logger.metadata(activity: UriHelper.log_safe_url(id))
    Logger.warning("Publisher refused to sign an outbound delivery as a remote actor")
    {:cancel, :remote_actor_cannot_publish}
  end

  def publish_one(%{inbox: inbox, json: json, actor: %User{local: true} = actor, id: id} = params) do
    safe_id = UriHelper.log_safe_url(id)
    safe_inbox = UriHelper.log_safe_url(inbox)
    Logger.debug("Federating #{safe_id} to #{safe_inbox}")

    with {:ok, uri, path} <- signature_uri(inbox),
         {:ok, json} <- prepare_delivery_json(json, inbox) do
      lock_id = delivery_lock_id(id, json, uri)

      :global.trans(lock_id, fn ->
        deliver_to_inbox(params, inbox, json, actor, uri, path, safe_id, safe_inbox)
      end)
    else
      {:cancel, reason} ->
        # Oban treats :ok as completion even though no request was sent.
        # A terminal cancellation preserves that distinction without retrying.
        Logger.metadata(activity: safe_id, inbox: safe_inbox)
        Logger.debug("Publisher skipped incompatible delivery: #{inspect(reason)}")
        {:cancel, reason}

      {:skip, reason} ->
        Logger.metadata(activity: safe_id, inbox: safe_inbox)
        Logger.debug("Publisher skipped incompatible delivery: #{inspect(reason)}")
        :ok

      {:error, reason} ->
        Logger.metadata(activity: safe_id, inbox: safe_inbox)
        Logger.debug("Publisher rejected malformed inbox #{safe_inbox}")
        {:cancel, reason}
    end
  end

  def publish_one(%{actor_id: actor_id} = params) do
    actor = User.get_cached_by_id(actor_id)

    params
    |> Map.delete(:actor_id)
    |> Map.put(:actor, actor)
    |> publish_one()
  end

  def publish_one(%{actor: _actor, id: id}) do
    Logger.metadata(activity: UriHelper.log_safe_url(id))
    Logger.debug("Publisher rejected malformed actor")
    {:cancel, :bad_request}
  end

  def publish_one(params) when is_map(params) do
    Logger.debug(
      "Publisher rejected malformed delivery params; keys=#{inspect(Map.keys(params))}"
    )

    {:cancel, :bad_request}
  end

  defp deliver_to_inbox(params, inbox, json, actor, uri, path, safe_id, safe_inbox) do
    synchronization =
      %{
        "collection-synchronization" => FollowersSynchronization.outbound_header(actor, inbox),
        "block-synchronization" => Outbound.outbound_header(actor, inbox, json)
      }
      |> Enum.reject(fn {_name, value} -> is_nil(value) end)
      |> Map.new()

    body_hash = :crypto.hash(:sha256, json)
    digest = "SHA-256=" <> Base.encode64(body_hash)

    date = Pleroma.Signature.signed_date()

    # HTTP Signatures cover the path and query actually sent to the inbox.
    # Some peers advertise query-bearing inbox URLs; signing only the path
    # makes an otherwise valid delivery fail their signature check.
    signed_path =
      if is_binary(uri.query) and not String.contains?(path, "?") do
        "#{path}?#{uri.query}"
      else
        path
      end

    signature_headers =
      %{
        "(request-target)": "post #{signed_path}",
        host: signature_host(uri),
        "content-length": byte_size(json),
        digest: digest,
        date: date
      }
      |> maybe_put_synchronization(synchronization)

    with signature when is_binary(signature) <- Pleroma.Signature.sign(actor, signature_headers),
         {:ok, %{status: code}} = result when code in 200..299 <-
           post_with_signature_fallback(
             inbox,
             json,
             actor,
             date,
             signature,
             digest,
             synchronization
           ),
         :ok <- publish_compatibility_companions(params) do
      if not Map.has_key?(params, :unreachable_since) || params[:unreachable_since] do
        Instances.record_delivery_success(inbox, source: "publisher")
      end

      result
    else
      {:error, :invalid_signing_key} ->
        Logger.metadata(activity: safe_id, inbox: safe_inbox)

        Logger.error(
          "Publisher cancelled delivery because the local actor has no valid signing key"
        )

        {:cancel, :invalid_signing_key}

      {:error, reason} when reason in [:invalid_address, :private_network_address] ->
        # Address admission refused this request before a remote delivery.
        # It must not poison host reachability or its delivery backoff.
        {:cancel, reason}

      {:error, {:error, reason}} when reason in [:invalid_address, :private_network_address] ->
        {:cancel, reason}

      {_post_result, %{status: status} = response} when status in [404, 405] ->
        case direct_inbox_shared_fallback(params, inbox) do
          fallback when is_binary(fallback) ->
            Logger.debug(
              "Publisher retrying unavailable direct inbox #{safe_inbox} at its same-origin shared inbox"
            )

            params
            |> Map.put(:inbox, fallback)
            |> Map.put(:shared_inbox_fallback, true)
            |> publish_one()

          nil ->
            handle_delivery_http_failure(params, inbox, safe_id, safe_inbox, response)
        end

      {_post_result, %{status: _code} = response} ->
        handle_delivery_http_failure(params, inbox, safe_id, safe_inbox, response)

      {:error, {:already_started, _}} ->
        Logger.debug("Publisher snoozing worker job due worker :already_started race condition")
        connection_pool_snooze()

      {:error, :pool_full} ->
        Logger.debug("Publisher snoozing worker job due to full connection pool")
        connection_pool_snooze()

      e ->
        Logger.metadata(activity: safe_id, inbox: safe_inbox)
        Logger.debug("Publisher failed to inbox #{safe_inbox}: #{inspect(e)}")

        if known_unreachable?(params) do
          {:cancel, :unreachable_host}
        else
          Instances.record_delivery_failure(inbox, e, source: "publisher")
          {:error, e}
        end
    end
  end

  defp handle_delivery_http_failure(params, inbox, safe_id, safe_inbox, response) do
    code = response.status
    Logger.metadata(activity: safe_id, inbox: safe_inbox, status: code)

    if is_integer(code) and code < 500 do
      Instances.record_delivery_response(inbox, code, source: "publisher")
    end

    Logger.debug(fn ->
      "Publisher failed to inbox #{safe_inbox} with status #{code}: " <>
        delivery_error_body(response)
    end)

    case Map.fetch(@terminal_delivery_statuses, code) do
      {:ok, :gone} ->
        Instances.record_gone(inbox, source: "publisher", status: code)
        {:cancel, :gone}

      {:ok, reason} ->
        {:cancel, reason}

      :error ->
        unless known_unreachable?(params) do
          Instances.record_delivery_failure(inbox, {:http, code},
            source: "publisher",
            status: code
          )
        end

        {:error, response}
    end
  end

  defp direct_inbox_shared_fallback(%{shared_inbox_fallback: true}, _inbox), do: nil

  defp direct_inbox_shared_fallback(_params, inbox) when is_binary(inbox) do
    with %User{shared_inbox: shared_inbox} when is_binary(shared_inbox) <-
           Repo.get_by(User, inbox: inbox),
         false <- shared_inbox == inbox,
         direct_uri <- URI.parse(inbox),
         shared_uri <- URI.parse(shared_inbox),
         true <- same_inbox_origin?(direct_uri, shared_uri) do
      shared_inbox
    else
      _other -> nil
    end
  rescue
    URI.Error -> nil
  end

  defp direct_inbox_shared_fallback(_params, _inbox), do: nil

  defp same_inbox_origin?(
         %URI{scheme: scheme, host: host, port: direct_port},
         %URI{scheme: scheme, host: host, port: shared_port}
       )
       when scheme in ["http", "https"] and is_binary(host) do
    (direct_port || URI.default_port(scheme)) == (shared_port || URI.default_port(scheme))
  end

  defp same_inbox_origin?(_direct_uri, _shared_uri), do: false

  defp delivery_lock_id(id, json, uri) do
    object_id =
      case Jason.decode(json) do
        {:ok, %{"object" => %{"id" => object_id}}} when is_binary(object_id) -> object_id
        {:ok, %{"object" => object_id}} when is_binary(object_id) -> object_id
        _ -> id
      end

    resource = {__MODULE__, :delivery, String.downcase(uri.host || ""), object_id}
    {resource, self()}
  end

  defp prepare_delivery_json(json, inbox) do
    software = delivery_software(inbox)

    if proof_covered_delivery?(json) do
      # An HTTP signature from this server cannot replace the original
      # document proof. Preserve the queued bytes, but still apply delivery
      # rules that can decline the original without converting it.
      if software == "bonfire", do: prepare_bonfire_delivery_json(json), else: {:ok, json}
    else
      prepare_unsigned_delivery_json(Marketplace.prepare_delivery_json(json, inbox), software)
    end
  end

  defp prepare_unsigned_delivery_json(json, software) do
    case software do
      "activitypods" -> {:ok, prepare_activitypods_delete_json(json)}
      "bonfire" -> prepare_bonfire_delivery_json(json)
      "bookwyrm" -> {:ok, prepare_bookwyrm_flag_json(json)}
      "flohmarkt" -> {:ok, prepare_flohmarkt_delivery_json(json)}
      "funkwhale" -> prepare_funkwhale_delivery_json(json)
      "ghost" -> {:ok, prepare_ghost_delivery_json(json)}
      "ibis" -> {:ok, prepare_link_delete_json(json)}
      "gancio" -> {:ok, prepare_gancio_event_json(json)}
      _ -> {:ok, json}
    end
  end

  defp proof_covered_delivery?(json) do
    case Jason.decode(json) do
      {:ok, document} -> proof_covered_document?(document)
      _ -> false
    end
  end

  defp proof_covered_document?(%{} = document) do
    proof_present?(document["proof"]) or
      proof_present?(document["signature"]) or
      proof_covered_document?(document["object"])
  end

  defp proof_covered_document?(documents) when is_list(documents),
    do: Enum.any?(documents, &proof_covered_document?/1)

  defp proof_covered_document?(_document), do: false

  defp proof_present?(%{} = proof), do: map_size(proof) > 0
  defp proof_present?(proofs) when is_list(proofs), do: Enum.any?(proofs, &proof_present?/1)
  defp proof_present?(_proof), do: false

  defp prepare_gancio_event_json(json) when is_binary(json) do
    with {:ok,
          %{"type" => type, "object" => %{"type" => "Event", "location" => location} = object} =
            activity}
         when type in ["Create", "Update"] <- Jason.decode(json) do
      normalized_location = normalize_gancio_location(location)

      if normalized_location == location do
        json
      else
        activity
        |> Map.put("object", Map.put(object, "location", normalized_location))
        |> Jason.encode()
        |> case do
          {:ok, encoded} -> encoded
          {:error, _reason} -> json
        end
      end
    else
      _ -> json
    end
  end

  defp normalize_gancio_location(%{"type" => type} = location)
       when type in ["Place", "VirtualLocation"] do
    Enum.reduce(["id", "url", "address"], location, fn field, acc ->
      case Map.fetch(acc, field) do
        {:ok, nil} -> Map.delete(acc, field)
        _ -> acc
      end
    end)
  end

  defp normalize_gancio_location(locations) when is_list(locations) do
    Enum.map(locations, &normalize_gancio_location/1)
  end

  defp normalize_gancio_location(location), do: location

  # BookWyrm models a Flag's `to` field as one actor URI rather than the
  # ActivityStreams one-or-many form. Pleroma reports normally put the reported
  # actor in `cc`, so adapt only the copy sent to a known BookWyrm inbox.
  defp prepare_bookwyrm_flag_json(json) do
    with {:ok, %{"type" => "Flag"} = data} <- Jason.decode(json),
         recipient when is_binary(recipient) <- bookwyrm_flag_recipient(data) do
      data
      |> Map.put("to", recipient)
      |> Map.update("cc", [], fn recipients ->
        recipients
        |> List.wrap()
        |> Enum.reject(&(&1 == recipient))
      end)
      |> Jason.encode!()
    else
      _ -> json
    end
  end

  defp bookwyrm_flag_recipient(data) do
    data
    |> Map.take(["to", "cc"])
    |> Map.values()
    |> Enum.flat_map(&List.wrap/1)
    |> Enum.find(&is_binary/1)
  end

  # Flohmarkt's root inbox processes instance Accepts without an audience and
  # its Delete handler requires a Tombstone-shaped object rather than the
  # standards-valid bare IRI used by Pleroma. Adapt only the copy delivered to
  # a known Flohmarkt inbox so other peers retain their normal wire format.
  defp prepare_flohmarkt_delivery_json(json) do
    with {:ok, data} when is_map(data) <- Jason.decode(json) do
      data =
        case data do
          %{"type" => "Accept"} ->
            data
            |> Map.put("to", [])
            |> Map.put("cc", [])

          %{"type" => "Delete", "object" => object_id} when is_binary(object_id) ->
            Map.put(data, "object", %{"id" => object_id, "type" => "Tombstone"})

          _ ->
            data
        end

      Jason.encode!(data)
    else
      _ -> json
    end
  end

  # Funkwhale models an ordinary library upload as four related ActivityPub
  # resources. Its update inboxes consequently validate Track, Artist, and
  # Album objects independently instead of accepting an Audio update as a
  # replacement for the complete graph. Keep the user's one edit atomic in
  # Unfathomably while adapting the delivery to that peer-side lifecycle.
  defp prepare_funkwhale_delivery_json(json) do
    case funkwhale_audio_update_activities(json) do
      {:ok, [track_update | _companions]} -> {:ok, Jason.encode!(track_update)}
      :not_applicable -> {:ok, prepare_funkwhale_audio_create_json(json)}
      {:error, reason} -> {:skip, reason}
    end
  end

  defp prepare_funkwhale_audio_create_json(json) do
    with {:ok, %{"type" => "Create", "object" => %{} = object} = activity} <-
           Jason.decode(json),
         prepared <- Transmogrifier.prefer_playable_audio_url(object),
         false <- prepared == object do
      activity
      |> Map.put("object", prepared)
      |> Jason.encode!()
    else
      _ -> json
    end
  end

  defp publish_compatibility_companions(%{inbox: inbox, json: json} = params) do
    if delivery_software(inbox) == "funkwhale" and not proof_covered_delivery?(json) do
      case funkwhale_audio_update_activities(json) do
        {:ok, [_track_update | companions]} -> publish_companions(params, companions)
        :not_applicable -> :ok
        {:error, reason} -> {:error, reason}
      end
    else
      :ok
    end
  end

  defp publish_companions(params, companions) do
    Enum.reduce_while(companions, :ok, fn activity, :ok ->
      companion_params =
        params
        |> Map.put(:id, activity["id"])
        |> Map.put(:json, Jason.encode!(activity))

      case publish_one(companion_params) do
        {:ok, _response} -> {:cont, :ok}
        :ok -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  defp funkwhale_audio_update_activities(json) do
    case Jason.decode(json) do
      {:ok,
       %{
         "id" => update_id,
         "type" => "Update",
         "object" => %{"type" => "Audio", "track" => %{} = track}
       } = update}
      when is_binary(update_id) ->
        album = track["album"]
        artist_credit = track["artist_credit"] |> List.wrap() |> List.first()
        artist = is_map(artist_credit) && artist_credit["artist"]

        if is_map(album) and is_map(artist_credit) and is_map(artist) do
          {:ok,
           [
             funkwhale_entity_update(update, update_id, "track", track),
             funkwhale_entity_update(update, update_id, "artist", artist),
             funkwhale_entity_update(update, update_id, "album", album)
           ]}
        else
          {:error, :funkwhale_audio_update_without_track_graph}
        end

      {:ok, %{"type" => "Update", "object" => %{"type" => "Audio"}}} ->
        {:error, :funkwhale_audio_update_without_track_graph}

      {:ok, _other_activity} ->
        :not_applicable

      {:error, _reason} ->
        {:error, :bad_request}
    end
  end

  defp funkwhale_entity_update(update, update_id, entity_name, entity) do
    update
    |> Map.put("id", update_id <> "/funkwhale/" <> entity_name)
    |> Map.put(
      "object",
      Map.put(entity, "@context", [
        "https://www.w3.org/ns/activitystreams",
        "https://funkwhale.audio/ns"
      ])
    )
  end

  # Stock Bonfire ValueFlows currently routes remote Proposal and Intent
  # Updates through create/2. A terminal update therefore leaves the original
  # offer active and creates a second, disconnected Proposal. Do not send that
  # destructive terminal update to Bonfire. A real local deletion still uses
  # the normal Delete path, where Bonfire can verify the source Tombstone. The
  # current stock ValueFlows deletion handler remains a peer-side limitation.
  # Nonterminal state changes remain ordinary Updates so future Bonfire
  # releases can apply them when support is added.
  defp prepare_bonfire_delivery_json(json) do
    with {:ok, %{"type" => "Update", "object" => %{"id" => object_id} = object}}
         when is_binary(object_id) <- Jason.decode(json),
         true <- valueflows_proposal?(object),
         state when state in ["fulfilled", "cancelled"] <- valueflows_state(object) do
      {:cancel, :bonfire_valueflows_terminal_update}
    else
      _ -> {:ok, json}
    end
  end

  defp valueflows_proposal?(%{"type" => types}) do
    types
    |> List.wrap()
    |> Enum.any?(&(&1 in ["ValueFlows:Proposal", "Proposal"]))
  end

  defp valueflows_proposal?(_object), do: false

  defp valueflows_state(object) do
    object["state"] || object["https://unfathomably.social/ns#state"]
  end

  # Ghost's ActivityPub post model accepts Note and Article, but not Page.
  # Local group roots remain Page for Threadiverse peers; only the copy sent
  # to a Ghost inbox is adapted, leaving the canonical stored object intact.
  defp prepare_ghost_delivery_json(json) do
    with {:ok,
          %{
            "type" => "Announce",
            "object" =>
              %{
                "type" => "Create",
                "object" => %{"type" => "Page"} = page
              } = create
          } = data} <- Jason.decode(json) do
      data
      |> Map.put("object", Map.put(create, "object", Map.put(page, "type", "Article")))
      |> Jason.encode!()
    else
      _ -> json
    end
  end

  # ActivityPods matches reply deletion before storing the activity. Its stock
  # matcher expects the compact `as:Note` former type; a bare `Note` misses the
  # handler and leaves the reply in the parent's collection. Keep the embedded
  # Tombstone and its stable id, changing only that peer-specific compact form.
  defp prepare_activitypods_delete_json(json) do
    with {:ok,
          %{"type" => "Delete", "object" => %{"id" => object_id, "type" => "Tombstone"} = object} =
            data}
         when is_binary(object_id) <- Jason.decode(json) do
      object =
        case Map.fetch(object, "formerType") do
          {:ok, former_type} ->
            Map.put(object, "formerType", activitypods_former_type(former_type))

          :error ->
            object
        end

      data
      |> Map.put("object", object)
      |> Jason.encode!()
    else
      _ -> json
    end
  end

  defp activitypods_former_type(types) when is_list(types),
    do: Enum.map(types, &activitypods_former_type/1)

  defp activitypods_former_type("Note"), do: "as:Note"
  defp activitypods_former_type(type), do: type

  # Ibis expects the target identifier directly. The standard Link form keeps
  # that peer compatible while other software retains the richer Tombstone
  # representation prepared by Transmogrifier.
  defp prepare_link_delete_json(json) do
    with {:ok,
          %{"type" => "Delete", "object" => %{"id" => object_id, "type" => "Tombstone"}} =
            data}
         when is_binary(object_id) <- Jason.decode(json) do
      data
      |> Map.put("object", object_id)
      |> Jason.encode!()
    else
      _ -> json
    end
  end

  defp delivery_software(inbox) do
    with %URI{host: host} = uri when is_binary(host) <- URI.parse(inbox),
         metadata when is_map(metadata) <- Instance.get_or_update_metadata(uri),
         software_name when is_binary(software_name) <-
           Map.get(metadata, :software_name) || Map.get(metadata, "software_name") do
      String.downcase(String.trim(software_name))
    else
      _ -> nil
    end
  rescue
    _ -> nil
  catch
    _, _ -> nil
  end

  defp post_with_signature_fallback(
         inbox,
         json,
         actor,
         date,
         signature,
         digest,
         synchronization
       ) do
    case DocumentBudget.run(fn budget ->
           with :ok <- DocumentBudget.start(budget, inbox) do
             request = fn ->
               if SignatureNegotiation.prefers_rfc9421?(inbox) do
                 post_rfc9421_first(
                   inbox,
                   json,
                   actor,
                   date,
                   signature,
                   digest,
                   synchronization,
                   budget
                 )
               else
                 post_legacy_first(
                   inbox,
                   json,
                   actor,
                   date,
                   signature,
                   digest,
                   synchronization,
                   budget
                 )
               end
             end

             # Every signature attempt and the one connection-close retry share the
             # same deadline. Otherwise an inbox can renew its delivery time budget
             # by rejecting each signature format in turn.
             {result, action} =
               case request.() do
                 {{:error, :closed}, _action} -> request.()
                 result -> result
               end

             {:delivery_result, result, action}
           end
         end) do
      {:delivery_result, result, action} ->
        apply_signature_action(inbox, action)
        result

      result ->
        result
    end
  end

  defp apply_signature_action(inbox, :forget), do: SignatureNegotiation.forget(inbox)

  defp apply_signature_action(inbox, :remember),
    do: SignatureNegotiation.remember_rfc9421(inbox)

  defp apply_signature_action(inbox, {:observe_response, response}),
    do: SignatureNegotiation.observe_response(inbox, response)

  defp apply_signature_action(_inbox, :none), do: :ok

  defp post_rfc9421_first(
         inbox,
         json,
         actor,
         date,
         signature,
         digest,
         synchronization,
         budget
       ) do
    case post_rfc9421(inbox, json, actor, date, synchronization, budget) do
      {:ok, %{status: status}} when status in [400, 401] ->
        {post_legacy(inbox, json, date, signature, digest, synchronization, budget), :forget}

      {:error, {:rfc9421_signing, _reason}} ->
        {post_legacy(inbox, json, date, signature, digest, synchronization, budget), :forget}

      result ->
        {result, :none}
    end
  end

  defp post_legacy_first(
         inbox,
         json,
         actor,
         date,
         signature,
         digest,
         synchronization,
         budget
       ) do
    legacy_result = post_legacy(inbox, json, date, signature, digest, synchronization, budget)

    case legacy_result do
      {:ok, %{status: status}} when status in [400, 401] ->
        retry_rfc9421(legacy_result, inbox, json, actor, date, synchronization, budget)

      {:ok, response} = result ->
        {result, {:observe_response, response}}

      result ->
        {result, :none}
    end
  end

  defp retry_rfc9421(legacy_result, inbox, json, actor, date, synchronization, budget) do
    case post_rfc9421(inbox, json, actor, date, synchronization, budget) do
      {:ok, %{status: status}} = result when status in 200..299 ->
        {result, :remember}

      {:error, {:rfc9421_signing, _reason}} ->
        {legacy_result, :none}

      {:error, _reason} = error ->
        # The second attempt's transport failure is retryable. Returning the
        # earlier authentication rejection would discard an undelivered post.
        {error, :none}

      result ->
        {result, :none}
    end
  end

  defp post_legacy(inbox, json, date, signature, digest, synchronization, budget) do
    headers =
      [
        {"Content-Type", "application/activity+json"},
        {"Date", date},
        {"signature", signature},
        {"digest", digest}
      ]
      |> maybe_add_synchronization_header(synchronization)

    HTTP.post(
      inbox,
      json,
      headers,
      @delivery_http_options
      |> Keyword.put(:public_only, true)
      |> Keyword.put(:document_budget, budget)
    )
  end

  defp post_rfc9421(inbox, json, actor, date, synchronization, budget) do
    content_digest = Pleroma.HTTP.MessageSignatures.content_digest(json)

    signed_headers =
      %{"content-digest" => content_digest}
      |> maybe_put_synchronization(synchronization)

    with {:ok, signature_headers} <-
           Pleroma.Signature.sign_rfc9421(actor, "POST", inbox, signed_headers) do
      headers =
        [
          {"Content-Type", "application/activity+json"},
          {"Content-Digest", content_digest},
          {"Date", date}
          | signature_headers
        ]
        |> maybe_add_synchronization_header(synchronization)

      HTTP.post(
        inbox,
        json,
        headers,
        @delivery_http_options
        |> Keyword.put(:public_only, true)
        |> Keyword.put(:document_budget, budget)
      )
    else
      {:error, reason} -> {:error, {:rfc9421_signing, reason}}
      error -> error
    end
  end

  defp maybe_put_synchronization(headers, synchronization),
    do: Map.merge(headers, synchronization)

  defp maybe_add_synchronization_header(headers, synchronization) do
    Enum.reduce(synchronization, headers, fn
      {"collection-synchronization", value}, headers ->
        [{"Collection-Synchronization", value} | headers]

      {"block-synchronization", value}, headers ->
        [{"Block-Synchronization", value} | headers]
    end)
  end

  defp signature_uri(inbox) when is_binary(inbox) do
    uri = URI.parse(inbox)

    with %URI{scheme: scheme, host: host} <- uri,
         true <- scheme in ["http", "https"],
         true <- is_binary(host),
         normalized_host when is_binary(normalized_host) <- Instances.host(inbox) do
      path = uri.path || "/"

      request_target =
        if Config.get([:activitypub, :sign_query_part], true) and is_binary(uri.query) do
          path <> "?" <> uri.query
        else
          path
        end

      {:ok, uri, request_target}
    else
      _ -> {:error, :bad_request}
    end
  rescue
    URI.Error -> {:error, :bad_request}
  end

  defp signature_uri(_), do: {:error, :bad_request}

  defp delivery_error_body(%{body: body}) when is_binary(body) do
    body
    |> String.slice(0, @delivery_error_body_limit)
    |> inspect()
  end

  defp delivery_error_body(_response), do: "no response body"

  defp known_unreachable?(%{unreachable_since: unreachable_since})
       when unreachable_since in [nil, false],
       do: false

  defp known_unreachable?(%{unreachable_since: _unreachable_since}), do: true
  defp known_unreachable?(_params), do: false

  defp connection_pool_snooze, do: {:snooze, 3}

  defp signature_host(%URI{port: port, scheme: scheme, host: host}) do
    if port == URI.default_port(scheme) do
      host
    else
      "#{host}:#{port}"
    end
  end

  def should_federate?(nil, _), do: false

  def should_federate?(inbox, public) when is_binary(inbox),
    do: federation_filter(public).(inbox)

  def should_federate?(_, true), do: true
  def should_federate?(_, _), do: false

  defp federation_filter(public) do
    simple_policy_allowed? = MRF.instance_filter()

    rejected_instances =
      [:mrf_simple, :reject]
      |> Config.get([])
      |> MRF.instance_list_from_tuples()
      |> MRF.subdomains_regex()

    quarantined_instances =
      [:instance, :quarantined_instances]
      |> Config.get([])
      |> MRF.instance_list_from_tuples()
      |> MRF.subdomains_regex()

    fn
      inbox when is_binary(inbox) ->
        host = uri_host(inbox)

        is_binary(host) and simple_policy_allowed?.(host) and
          !MRF.subdomain_match?(rejected_instances, host) and
          (public or !MRF.subdomain_match?(quarantined_instances, host))

      _inbox ->
        false
    end
  end

  @context_actor_types ["Application", "Group", "Organization", "Service"]

  @spec recipients(User.t(), Activity.t()) :: [[User.t()]]
  defp recipients(actor, activity) do
    followers =
      if actor.follower_address in activity.recipients do
        actor
        |> User.get_external_followers()
        |> maybe_skip_group_announce_origin(actor, activity)
      else
        []
      end

    # A remote interaction means that server has a cached copy of this
    # globally public object, even when its actor does not follow the author.
    # Send public edits to those known readers; private Updates retain their
    # original audience. Deletes continue to reach all known interactors.
    interaction_recipients =
      with %Activity{data: %{"type" => type}} <- activity,
           true <-
             type == "Delete" or
               (type == "Update" and
                  Pleroma.Constants.as_public() in List.wrap(activity.recipients)),
           %Object{id: object_id, data: %{"id" => object_ap_id}} <-
             Object.normalize(activity, fetch: false),
           delivered_users <- User.get_delivered_users_by_object_id(object_id),
           interacting_users <- User.get_remote_interactors_by_object_ap_id(object_ap_id) do
        Enum.uniq_by(delivered_users ++ interacting_users, & &1.id)
      else
        _ ->
          []
      end

    mentioned = Pleroma.Web.Federator.Publisher.remote_users(actor, activity)

    non_mentioned =
      (followers ++ (interaction_recipients -- mentioned))
      |> maybe_skip_reply_target_host_followers(mentioned, activity)

    [mentioned, non_mentioned]
  end

  # Actor-shaped resources such as groups and 3D models own the context of a
  # reply. Some servers expose a separate inbox for every resource, omit a
  # shared inbox, and deduplicate an activity globally before applying the
  # recipient-specific handler. Sending the same reply concurrently to the
  # resource and an unrelated follower on that host can therefore make the
  # follower copy win and discard the native comment. The context owner is the
  # authoritative delivery for its host; followers on other hosts remain
  # untouched.
  defp maybe_skip_reply_target_host_followers(followers, mentioned, activity) do
    target_hosts =
      if reply_activity?(activity) do
        mentioned
        |> Enum.filter(&(&1.actor_type in @context_actor_types))
        |> Enum.map(&uri_host(&1.ap_id))
        |> Enum.reject(&is_nil/1)
        |> MapSet.new()
      else
        MapSet.new()
      end

    if MapSet.size(target_hosts) == 0 do
      followers
    else
      Enum.reject(followers, fn follower ->
        MapSet.member?(target_hosts, uri_host(follower.ap_id))
      end)
    end
  end

  defp reply_activity?(%Activity{data: %{"type" => "Create", "object" => object}})
       when is_map(object),
       do: is_binary(object["inReplyTo"])

  defp reply_activity?(%Activity{data: %{"type" => "Create", "object" => object_id}})
       when is_binary(object_id) do
    match?(
      %Object{data: %{"inReplyTo" => in_reply_to}} when is_binary(in_reply_to),
      Object.get_cached_by_ap_id(object_id)
    )
  end

  defp reply_activity?(_activity), do: false

  defp maybe_skip_group_announce_origin(
         followers,
         %User{actor_type: "Group"},
         %Activity{data: %{"type" => "Announce", "object" => object_ap_id}}
       )
       when is_binary(object_ap_id) do
    with origin_host when is_binary(origin_host) <- announce_origin_host(object_ap_id) do
      Enum.reject(followers, fn %User{ap_id: ap_id} ->
        uri_host(ap_id) == origin_host
      end)
    else
      _ -> followers
    end
  end

  defp maybe_skip_group_announce_origin(followers, _actor, _activity), do: followers

  defp announce_origin_host(object_ap_id) do
    case Object.get_cached_by_ap_id(object_ap_id) do
      %Object{data: %{"actor" => object_actor}} when is_binary(object_actor) ->
        uri_host(object_actor)

      _ ->
        uri_host(object_ap_id)
    end
  end

  defp get_cc_ap_ids(ap_id, recipients) do
    host = uri_host(ap_id)

    if is_binary(host) do
      recipients
      |> Enum.filter(fn %User{ap_id: ap_id} -> uri_host(ap_id) == host end)
      |> Enum.map(& &1.ap_id)
    else
      []
    end
  end

  # A shared inbox cannot identify a blind recipient after bto/bcc are removed.
  defp blind_safe_inbox(activity, user, visible_recipients) do
    if MapSet.member?(visible_recipients, user.ap_id) do
      determine_inbox(activity, user)
    else
      user.inbox
    end
  end

  defp maybe_use_sharedinbox(%User{shared_inbox: nil, inbox: inbox}), do: inbox
  defp maybe_use_sharedinbox(%User{shared_inbox: shared_inbox}), do: shared_inbox

  @doc """
  Determine a user inbox to use based on heuristics.  These heuristics
  are based on an approximation of the ``sharedInbox`` rules in the
  [ActivityPub specification][ap-sharedinbox].

  Please do not edit this function (or its children) without reading
  the spec, as editing the code is likely to introduce some breakage
  without some familiarity.

     [ap-sharedinbox]: https://www.w3.org/TR/activitypub/#shared-inbox-delivery
  """
  def determine_inbox(
        %Activity{data: activity_data},
        %User{inbox: inbox} = user
      ) do
    to = activity_data["to"] || []
    cc = activity_data["cc"] || []
    type = activity_data["type"]

    cond do
      type == "Accept" && flohmarkt_service_actor?(user) ->
        flohmarkt_instance_inbox(inbox)

      shared_inbox_delivery?(type, to, cc) ->
        maybe_use_sharedinbox(user)

      true ->
        inbox
    end
  end

  defp shared_inbox_delivery?(type, to, cc) do
    type == "Delete" or public_audience?(to, cc) or length(to) + length(cc) > 1
  end

  defp public_audience?(to, cc),
    do: Constants.as_public() in to or Constants.as_public() in cc

  # Flohmarkt 0.21 advertises a personal inbox for its instance actor, but that
  # route acknowledges Accept activities without processing them. Its root
  # inbox owns the instance-follow state machine.
  defp flohmarkt_service_actor?(%User{ap_id: ap_id, inbox: inbox}) do
    flohmarkt_instance_actor?(ap_id) && delivery_software(inbox) == "flohmarkt"
  end

  defp flohmarkt_instance_actor?(ap_id) when is_binary(ap_id) do
    case URI.parse(ap_id) do
      %URI{path: path} when is_binary(path) -> String.ends_with?(path, "/users/instance")
      _ -> false
    end
  end

  defp flohmarkt_instance_actor?(_ap_id), do: false

  defp flohmarkt_instance_inbox(inbox) do
    case URI.parse(inbox) do
      %URI{scheme: scheme, authority: authority}
      when is_binary(scheme) and is_binary(authority) ->
        "#{scheme}://#{authority}/inbox"

      _ ->
        inbox
    end
  end

  @doc """
  Publishes an activity to its visible and blind recipients.
  """

  def publish(%User{} = actor, %Activity{} = activity), do: publish(actor, activity, [])

  def publish(%User{local: false}, %Activity{}, options) when is_list(options),
    do: {:cancel, :remote_actor_cannot_publish}

  def publish(%User{} = actor, %Activity{} = activity, options) when is_list(options) do
    if Pleroma.Federation.enabled?() do
      with :ok <- do_publish(actor, activity, options),
           :ok <- record_outbound_create_receipts(actor, activity) do
        clear_delete_delivery_receipts(activity)
        :ok
      end
    else
      :ok
    end
  end

  # Receipts include non-followers who fetched an object. Failed or partial
  # scheduling must preserve them so a retry selects the same recipients.
  # Once every inbox job is stored, its payload owns the remaining delivery.
  defp clear_delete_delivery_receipts(%Activity{data: %{"type" => "Delete"}} = activity) do
    case Object.normalize(activity, fetch: false) do
      %Object{id: object_id} -> Delivery.delete_all_by_object_id(object_id)
      _ -> :ok
    end
  end

  defp clear_delete_delivery_receipts(_activity), do: :ok

  # Keep one compact receipt per reachable inbox for directly addressed Create
  # recipients. A later Delete must still reach a peer that received the post
  # even if the address is no longer present in the Delete audience.
  defp record_outbound_create_receipts(
         %User{} = actor,
         %Activity{data: %{"type" => "Create"}} = activity
       ) do
    case Object.normalize(activity, fetch: false) do
      %Object{id: object_id} when is_integer(object_id) ->
        record_outbound_create_receipts(actor, activity, object_id)

      _ ->
        :ok
    end
  end

  defp record_outbound_create_receipts(_actor, _activity), do: :ok

  defp record_outbound_create_receipts(actor, activity, object_id) do
    data = activity.data
    visible_recipients = MapSet.new(List.wrap(data["to"]) ++ List.wrap(data["cc"]))
    should_federate? = federation_filter(is_public?(activity))

    receipt_recipients =
      actor
      |> Pleroma.Web.Federator.Publisher.remote_users(activity)
      |> Enum.filter(& &1.is_active)
      |> Enum.map(fn user ->
        {user, blind_safe_inbox(activity, user, visible_recipients)}
      end)
      |> Enum.filter(fn {_user, inbox} ->
        is_binary(inbox) and should_federate?.(inbox)
      end)
      |> Enum.uniq_by(&elem(&1, 1))

    reachable_inboxes =
      receipt_recipients
      |> Enum.map(&elem(&1, 1))
      |> Instances.filter_reachable()
      |> Enum.map(fn {inbox, _unreachable_since} -> inbox end)
      |> MapSet.new()

    receipt_recipients
    |> Enum.filter(fn {_user, inbox} -> MapSet.member?(reachable_inboxes, inbox) end)
    |> Enum.reduce_while(:ok, fn {user, _inbox}, :ok ->
      case Delivery.create(object_id, user.id) do
        {:ok, _receipt} ->
          {:cont, :ok}

        {:error, reason} ->
          {:halt, {:error, {:outbound_delivery_receipt_failed, user.ap_id, reason}}}
      end
    end)
  end

  defp do_publish(actor, %Activity{data: data} = activity, options) do
    if blind_audience?(data) do
      publish_blind(actor, activity, options)
    else
      publish_visible(actor, activity, options)
    end
  end

  defp blind_audience?(data) do
    List.wrap(data["bto"]) != [] or List.wrap(data["bcc"]) != []
  end

  defp publish_blind(actor, activity, options) do
    public = is_public?(activity)
    {:ok, data} = Transmogrifier.prepare_outgoing(activity.data)
    data = QuoteToLinkTagPolicy.add_object_link_tag(data)
    {actor, activity, data} = maybe_replace_actor(actor, activity, data)

    [priority_recipients, recipients] = recipients(actor, activity)
    all_recipients = priority_recipients ++ recipients
    visible_recipients = MapSet.new(List.wrap(data["to"]) ++ List.wrap(data["cc"]))
    should_federate? = federation_filter(public)

    inboxes =
      [priority_recipients, recipients]
      |> Enum.map(fn recipients ->
        recipients
        |> Enum.map(fn %User{} = user ->
          blind_safe_inbox(activity, user, visible_recipients)
        end)
        |> Enum.uniq()
        |> Enum.filter(should_federate?)
        |> Instances.filter_reachable()
      end)

    [priority_inboxes, inboxes] = inboxes
    inboxes = [priority_inboxes, Map.drop(inboxes, Map.keys(priority_inboxes))]

    delivery = %{
      actor: actor,
      activity: activity,
      data: data,
      recipients: all_recipients,
      visible_recipients: visible_recipients,
      options: options
    }

    Repo.checkout(fn -> enqueue_blind_groups(inboxes, delivery) end)
  end

  # Publishes an activity to all relevant peers.
  defp publish_visible(actor, activity, options) do
    public = is_public?(activity)

    {:ok, data} = Transmogrifier.prepare_outgoing(activity.data)
    data = Pleroma.Web.ActivityPub.PollVoteWire.prepare(data)
    {actor, activity, data} = maybe_replace_actor(actor, activity, data)
    activity = delivery_activity(activity, data)

    json =
      data
      |> Map.put_new("cc", [])
      |> BlindRecipients.omit()
      |> Jason.encode!()

    should_federate? = federation_filter(public)

    [priority_inboxes, inboxes] =
      actor
      |> recipients(activity)
      |> Enum.map(fn recipients ->
        recipients
        |> Enum.map(fn %User{} = user ->
          determine_inbox(activity, user)
        end)
        |> Enum.uniq()
        |> Enum.filter(should_federate?)
      end)

    inboxes = inboxes -- priority_inboxes

    result =
      [{priority_inboxes, 0}, {inboxes, 1}]
      |> Enum.reduce_while(:ok, fn {inboxes, priority}, :ok ->
        result =
          inboxes
          |> Instances.filter_reachable()
          |> Enum.reduce_while(:ok, fn {inbox, unreachable_since}, :ok ->
            result =
              enqueue_delivery(
                actor,
                activity.data["id"],
                inbox,
                json,
                unreachable_since,
                priority,
                options
              )

            continue_enqueue(result)
          end)

        case result do
          :ok -> {:cont, :ok}
          {:error, _reason} = error -> {:halt, error}
        end
      end)

    with :ok <- result do
      maybe_publish_relay(public, activity, actor, json, options)
    end
  end

  defp enqueue_blind_groups(groups, delivery) do
    groups
    |> Enum.with_index()
    |> Enum.reduce_while(:ok, fn {inboxes, priority}, :ok ->
      result = enqueue_blind_group(inboxes, priority, delivery)
      continue_enqueue(result)
    end)
  end

  defp enqueue_blind_group(inboxes, priority, delivery) do
    Enum.reduce_while(inboxes, :ok, fn {inbox, unreachable_since}, :ok ->
      json = blind_delivery_json(inbox, delivery)
      options = blind_delivery_options(inbox, delivery)

      result =
        enqueue_delivery(
          delivery.actor,
          delivery.activity.data["id"],
          inbox,
          json,
          unreachable_since,
          priority,
          options
        )

      continue_enqueue(result)
    end)
  end

  defp blind_delivery_options(inbox, delivery) do
    if Enum.any?(delivery.recipients, fn user ->
         user.inbox == inbox and not MapSet.member?(delivery.visible_recipients, user.ap_id)
       end) do
      # Both HA nodes understand this flag on queued jobs during a rolling
      # upgrade. It prevents a second route attempt after a personal inbox
      # rejects delivery, since shared inboxes cannot identify blind recipients.
      Keyword.put(delivery.options, :personal_inbox_only, true)
    else
      delivery.options
    end
  end

  defp blind_delivery_json(inbox, delivery) do
    %User{ap_id: ap_id} =
      Enum.find(delivery.recipients, fn user ->
        blind_safe_inbox(delivery.activity, user, delivery.visible_recipients) == inbox
      end)

    # Only openly addressed actors may appear in cc. List-expanded BCC
    # recipients stay private even when they share a host.
    cc =
      delivery.recipients
      |> Enum.filter(&MapSet.member?(delivery.visible_recipients, &1.ap_id))
      |> then(&get_cc_ap_ids(ap_id, &1))

    cc =
      if Constants.as_public() in Map.get(delivery.data, "cc", []) and
           Constants.as_public() not in cc do
        [Constants.as_public() | cc]
      else
        cc
      end

    delivery.data
    |> Map.put("cc", cc)
    |> BlindRecipients.omit()
    |> Jason.encode!()
  end

  defp enqueue_delivery(
         actor,
         activity_id,
         inbox,
         json,
         unreachable_since,
         priority,
         options
       ) do
    params =
      %{
        inbox: inbox,
        json: json,
        actor_id: actor.id,
        id: activity_id,
        unreachable_since: unreachable_since
      }
      |> maybe_put_delivery_key(options)
      |> maybe_disable_shared_inbox_fallback(options)

    case Pleroma.Web.Federator.Publisher.enqueue_one(
           __MODULE__,
           params,
           priority: priority
         ) do
      {:ok, %Oban.Job{}} ->
        :ok

      {:error, reason} ->
        {:error, {:delivery_enqueue_failed, UriHelper.log_safe_url(inbox), reason}}

      result ->
        {:error, {:invalid_delivery_enqueue_result, UriHelper.log_safe_url(inbox), result}}
    end
  end

  defp maybe_disable_shared_inbox_fallback(params, options) do
    if Keyword.get(options, :personal_inbox_only) == true do
      Map.put(params, :shared_inbox_fallback, true)
    else
      params
    end
  end

  defp continue_enqueue(:ok), do: {:cont, :ok}
  defp continue_enqueue({:error, _reason} = error), do: {:halt, error}

  defp maybe_put_delivery_key(params, options) do
    case Keyword.get(options, :delivery_key) do
      delivery_key
      when is_binary(delivery_key) and byte_size(delivery_key) > 0 and
             byte_size(delivery_key) <= 256 ->
        Map.put(params, :delivery_key, delivery_key)

      _ ->
        params
    end
  end

  # Direct inbox jobs must exist before the relay Announce is created. If
  # either insertion fails, the owning publish worker retries while the unique
  # delivery jobs prevent already-inserted work from being duplicated.
  defp maybe_publish_relay(
         true,
         %Activity{id: id, data: %{"type" => "Create"}} = activity,
         _actor,
         _json,
         _options
       )
       when is_binary(id) do
    if Config.get([:instance, :allow_relay]) do
      Logger.debug(fn ->
        "Relaying #{UriHelper.log_safe_url(activity.data["id"])} out"
      end)

      case Relay.publish(activity) do
        {:ok, %Activity{}} -> :ok
        {:error, reason} -> {:error, {:relay_publish_failed, reason}}
        result -> {:error, {:invalid_relay_publish_result, result}}
      end
    else
      :ok
    end
  end

  # Some compatibility callers prepare a valid Create before it has a local
  # database identifier. Direct inbox delivery can use its ActivityPub id, but
  # relay mirroring cannot repeat an activity that does not yet exist locally.
  defp maybe_publish_relay(
         true,
         %Activity{data: %{"type" => "Create"}},
         _actor,
         _json,
         _options
       ),
       do: :ok

  # ActivityRelay forwards Update and Delete verbatim rather than wrapping
  # them in Announce. Send those public lifecycle activities to followed relay
  # actors so relay-only subscribers do not retain stale or deleted objects.
  # Current ActivityRelay releases model `tag` and `audience` as one object and
  # crash while deserializing the valid empty-list forms used by
  # ActivityStreams. Omitting those semantically empty fields only from the
  # relay copy preserves ordinary peer payloads and lets the relay forward the
  # lifecycle activity.
  # Other verbs remain excluded: a relay must not amplify likes, follows,
  # private traffic, or application-specific control activities.
  defp maybe_publish_relay(
         true,
         %Activity{data: %{"type" => type}} = activity,
         %User{} = actor,
         json,
         options
       )
       when type in ["Update", "Delete"] do
    if Config.get([:instance, :allow_relay]) do
      should_federate? = federation_filter(true)
      relay_json = prepare_relay_delivery_json(json)

      relay_followers = Relay.following()

      relay_followers
      |> Enum.map(&User.get_cached_by_ap_id/1)
      |> Enum.filter(&match?(%User{local: false}, &1))
      |> Enum.map(&determine_inbox(activity, &1))
      |> Enum.uniq()
      |> Enum.filter(should_federate?)
      |> Instances.filter_reachable()
      |> Enum.reduce_while(:ok, fn {inbox, unreachable_since}, :ok ->
        result =
          enqueue_delivery(
            actor,
            activity.data["id"],
            inbox,
            relay_json,
            unreachable_since,
            1,
            options
          )

        continue_enqueue(result)
      end)
    else
      :ok
    end
  end

  defp maybe_publish_relay(_public, _activity, _actor, _json, _options), do: :ok

  defp prepare_relay_delivery_json(json) do
    with {:ok, %{"type" => type} = activity} <- Jason.decode(json),
         false <- proof_covered_document?(activity),
         true <- type in ["Update", "Delete"] do
      activity
      |> drop_empty_relay_field("audience")
      |> Map.update("object", nil, fn
        %{"tag" => []} = object -> Map.delete(object, "tag")
        object -> object
      end)
      |> Jason.encode!()
    else
      _ -> json
    end
  end

  defp drop_empty_relay_field(data, key) do
    if Map.get(data, key) == [], do: Map.delete(data, key), else: data
  end

  defp delivery_activity(%Activity{} = activity, data) do
    # Transmogrifier may translate both an object's identifier and its audience
    # for a native remote representation. Inbox selection must use that same
    # representation or one signed activity can be delivered through recipients
    # that are absent from its wire payload. Preserve already-resolved database
    # recipients when the translation did not alter the audience.
    {original_recipients, _to, _cc} = ActivityPub.get_recipients(activity.data)
    {prepared_recipients, _to, _cc} = ActivityPub.get_recipients(data)

    recipients =
      if MapSet.equal?(MapSet.new(original_recipients), MapSet.new(prepared_recipients)) do
        activity.recipients
      else
        prepared_recipients
      end

    %Activity{activity | data: data, recipients: recipients}
  end

  defp maybe_replace_actor(%User{} = actor, %Activity{} = activity, data) do
    if data["actor"] == actor.ap_id do
      {actor, activity, data}
    else
      case User.get_cached_by_ap_id(data["actor"]) do
        %User{local: true} = replacement ->
          {replacement, %Activity{activity | actor: replacement.ap_id}, data}

        _ ->
          {actor, activity, data}
      end
    end
  end

  def gather_webfinger_links(%User{} = user) do
    [
      %{"rel" => "self", "type" => "application/activity+json", "href" => user.ap_id},
      %{
        "rel" => "self",
        "type" => "application/ld+json; profile=\"https://www.w3.org/ns/activitystreams\"",
        "href" => user.ap_id
      },
      %{
        "rel" => "http://ostatus.org/schema/1.0/subscribe",
        "template" => "#{Pleroma.Web.Endpoint.url()}/ostatus_subscribe?acct={uri}"
      }
    ]
  end

  def gather_nodeinfo_protocol_names, do: ["activitypub"]

  defp uri_host(uri) when is_binary(uri) do
    Instances.host(uri)
  end

  defp uri_host(_), do: nil
end

# end of publisher.ex
