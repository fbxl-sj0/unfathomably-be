# Project: Unfathomably incoming ActivityPub
# File: incoming_activity.ex
# Purpose: Reconcile and dispatch remote activities through one ingestion path.
# Responsibilities: Bridge compatibility, duplicate identity and resource dispatch.
# Does not authenticate HTTP requests, relax origin containment or perform delivery.
defmodule Pleroma.Web.ActivityPub.IncomingActivity do
  @moduledoc false

  alias Pleroma.Activity
  alias Pleroma.ATProto.BridgyCompat
  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.CustomObject
  alias Pleroma.Web.ActivityPub.Pipeline
  alias Pleroma.Web.ActivityPub.Transmogrifier
  alias Pleroma.Web.ActivityPub.Utils

  # Inbox authentication and fetched-document containment stay with their
  # callers. Once admitted, both paths apply identical bridge reconciliation
  # and collision rules before validators, MRF and transactional side effects.
  def handle(params, options \\ []) do
    BridgyCompat.handle_incoming(params, fn reconciled ->
      Pleroma.Nostr.MostrCompat.handle_incoming(
        reconciled,
        &handle_reconciled_incoming(&1, options)
      )
    end)
  end

  # A direct catalogue resource is an Object, not an inbox activity. Preserve
  # that contract while using the same validator/MRF/persistence pipeline.
  def handle_resource(data, options \\ []) do
    meta = options |> Keyword.put(:local, false) |> Keyword.put(:do_not_federate, true)

    case Pipeline.common_pipeline(data, meta) do
      {:ok, %Object{} = object, _meta} -> {:ok, object}
      {:error, _reason} = error -> error
      {:reject, _reason} = error -> error
    end
  end

  defp handle_reconciled_incoming(params, options) do
    case Activity.normalize(params["id"]) do
      nil ->
        Transmogrifier.handle_incoming(params, options)

      %Activity{} = activity ->
        maybe_reprocess_colliding_activity(activity, params, options)
    end
  end

  # Some worker-driven peers reuse an exact Follow URI after the old Follow
  # has been undone. Let an identity-matched Follow reach Pipeline, where the
  # persisted matching Undo and current relationship state are checked before
  # any side effects can run. Other activity ID collisions remain terminal.
  defp maybe_reprocess_colliding_activity(
         %Activity{data: stored},
         %{"type" => "Follow"} = params,
         options
       ) do
    if same_follow_identity?(stored, params) do
      Transmogrifier.handle_incoming(params, options)
    else
      {:error, :already_present}
    end
  end

  defp maybe_reprocess_colliding_activity(
         %Activity{} = _activity,
         %{"type" => "Create", "object" => object} = params,
         options
       ) do
    if CustomObject.custom_object?(object) do
      Transmogrifier.handle_incoming(params, options)
    else
      {:error, :already_present}
    end
  end

  #
  # BookWyrm uses the original Create activity ID again when it deletes a
  # status. The duplicate guard must not confuse that lifecycle transition
  # with a retransmitted Create. Give the inbound Delete a stable local ID so
  # normal Delete validation still decides whether the actor has authority.
  #
  defp maybe_reprocess_colliding_activity(
         %Activity{data: %{"type" => "Create", "object" => existing_object}},
         %{"id" => id, "type" => "Delete", "object" => deleted_object} = params,
         options
       ) do
    if Utils.get_ap_id(existing_object) == Utils.get_ap_id(deleted_object) do
      params
      |> Map.put("id", id <> "#unfathomably-delete")
      |> Transmogrifier.handle_incoming(options)
    else
      {:error, :already_present}
    end
  end

  defp maybe_reprocess_colliding_activity(%Activity{}, _params, _options),
    do: {:error, :already_present}

  defp same_follow_identity?(stored, incoming) do
    Enum.all?(["id", "type", "actor"], fn key -> stored[key] == incoming[key] end) and
      Utils.get_ap_id(stored["object"]) == Utils.get_ap_id(incoming["object"])
  end
end

# end of incoming_activity.ex
