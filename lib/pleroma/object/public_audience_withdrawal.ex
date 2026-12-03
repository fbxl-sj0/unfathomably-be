# Unfathomably public audience withdrawal
# File: public_audience_withdrawal.ex
# Purpose: Revoke a public grant without making an ordinary edit widen access.
# Responsibilities: Explicit audience narrowing, canonical Create projections
# and cancellation of serialized deliveries that have not started.
# This module does not authenticate an Update, retract bytes already delivered,
# rewrite historical Update activities or select a signing identity.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Object.PublicAudienceWithdrawal do
  import Ecto.Query

  alias Pleroma.Activity
  alias Pleroma.CachePrivacyRepair
  alias Pleroma.Object
  alias Pleroma.Repo

  @cachex Pleroma.Config.get([:cachex, :provider], Cachex)
  @public "https://www.w3.org/ns/activitystreams#Public"
  @queued_states ~w[available scheduled retryable suspended]

  # Both fields must be explicit. A partial profile/bookkeeping Update must
  # not accidentally turn an omitted recipient field into a privacy request.
  # Re-publication is not inferred here: ordinary edits retain their old grant.
  def narrow(result, original, incoming) do
    with true <- public?(original),
         {:ok, to} <- recipient_field(incoming, "to"),
         {:ok, cc} <- recipient_field(incoming, "cc"),
         false <- @public in to or @public in cc do
      data =
        result.data
        |> Map.merge(%{"to" => to, "cc" => cc})
        |> Map.drop(["bto", "bcc"])
        |> remove_public_audience()

      # This is an access edit, not bookkeeping. Advance its protocol timestamp
      # and keep it ordered so an older public representation cannot win later.
      %{result | data: data, edited: true, updated: true}
    else
      _ -> result
    end
  end

  def public?(data) when is_map(data) do
    @public in List.wrap(data["to"]) or @public in List.wrap(data["cc"])
  end

  def public?(_data), do: false

  # Wire addressing may use embedded IDs and blind or native audiences. Inspect
  # only addressing fields, never content that happens to contain the public URI.
  def public_payload?(data) when is_map(data) do
    Enum.any?(~w[to cc bto bcc audience], &public_recipient?(data[&1])) or
      public_payload?(data["object"])
  end

  def public_payload?(objects) when is_list(objects),
    do: Enum.any?(objects, &public_payload?/1)

  def public_payload?(_data), do: false

  defp public_recipient?(@public), do: true
  defp public_recipient?(%{"id" => @public}), do: true
  defp public_recipient?(%{"href" => @public}), do: true

  defp public_recipient?(recipients) when is_list(recipients),
    do: Enum.any?(recipients, &public_recipient?/1)

  defp public_recipient?(_recipient), do: false

  def withdrawn?(original, current), do: public?(original) and not public?(current)

  # Extension objects use a merge-based updater. Do not retain hidden recipients
  # or a stale public audience when that updater withdraws its public grant.
  def sanitize(original, current) do
    if withdrawn?(original, current),
      do: current |> Map.drop(["bto", "bcc"]) |> remove_public_audience(),
      else: current
  end

  defp recipient_field(data, name) when is_map(data) do
    with {:ok, value} <- Map.fetch(data, name) do
      recipient_values(value)
    end
  end

  defp recipient_field(_data, _name), do: :error

  defp recipient_values(nil), do: {:ok, []}

  defp recipient_values(value) when is_binary(value) and value != "" do
    if String.valid?(value), do: {:ok, [value]}, else: :error
  end

  defp recipient_values(values) when is_list(values) do
    if Enum.all?(values, &(is_binary(&1) and &1 != "" and String.valid?(&1))),
      do: {:ok, Enum.uniq(values)},
      else: :error
  end

  defp recipient_values(_values), do: :error

  defp remove_public_audience(data) do
    case Map.fetch(data, "audience") do
      {:ok, value} ->
        case recipient_values(value) do
          {:ok, values} -> Map.put(data, "audience", Enum.reject(values, &(&1 == @public)))
          _ -> Map.delete(data, "audience")
        end

      :error ->
        data
    end
  end

  @doc """
  Synchronizes derived Create envelopes inside the authorized object's lock.

  Envelope and pending-job mutations use the same Repo transaction as the
  object update. Already-executing deliveries are left alone because their
  remote outcome cannot be recalled. The publisher also checks the current
  object, covering delivery jobs inserted after this cancellation pass.
  """
  def synchronize(%Object{data: original}, %Object{data: current} = object) do
    if withdrawn?(original, current) do
      with :ok <- synchronize_withdrawal(object),
           {:ok, _job} <- CachePrivacyRepair.enqueue_public_transition(original, current) do
        :ok
      end
    else
      :ok
    end
  end

  defp synchronize_withdrawal(%Object{data: %{"id" => id, "actor" => actor}} = object)
       when is_binary(id) and is_binary(actor) do
    with true <- Repo.in_transaction?(),
         true <- Oban.config().repo == Repo do
      id
      |> Activity.create_by_object_ap_id()
      |> where([activity], activity.actor == ^actor)
      |> order_by([activity], asc: activity.id)
      |> lock("FOR UPDATE")
      # Cursor batches bound memory even for legacy duplicate Create envelopes.
      |> Repo.stream(max_rows: 100)
      |> Enum.reduce_while(:ok, &synchronize_streamed_create(&1, &2, object))
    else
      _ -> {:error, :unsafe_withdrawal_transaction}
    end
  end

  defp synchronize_withdrawal(_object), do: {:error, :invalid_withdrawal_object}

  defp synchronize_streamed_create(activity, :ok, object) do
    case synchronize_create(activity, object) do
      :ok -> {:cont, :ok}
      {:error, _reason} = error -> {:halt, error}
    end
  end

  defp synchronize_create(%Activity{} = activity, %Object{data: current}) do
    data =
      activity.data
      |> Map.drop(["to", "cc", "bto", "bcc", "audience"])
      |> Map.merge(Map.take(current, ["to", "cc", "audience"]))
      |> replace_embedded_object(current)

    {recipients, _, _} = Pleroma.Web.ActivityPub.ActivityPub.get_recipients(data)

    with {:ok, _activity} <-
           activity
           |> Ecto.Changeset.change(data: data, recipients: recipients)
           |> Repo.update(),
         :ok <- cancel_undelivered(activity),
         {:ok, _} <- Activity.HTML.invalidate_cache_for(activity.id) do
      invalidate_response(activity.data["id"])
    end
  end

  defp replace_embedded_object(%{"object" => object} = data, current) when is_map(object),
    do: Map.put(data, "object", current)

  defp replace_embedded_object(data, _current), do: data

  defp cancel_undelivered(%Activity{data: %{"id" => id}}) when is_binary(id) do
    query =
      from(job in Oban.Job,
        where: job.worker == "Pleroma.Workers.PublisherWorker",
        where: job.state in ^@queued_states,
        where: job.args["op"] == "publish_one",
        where: job.args["params"]["id"] == ^id
      )

    with {:ok, _count} <- Oban.cancel_all_jobs(query), do: :ok
  end

  defp cancel_undelivered(_activity), do: :ok

  defp invalidate_response(id) when is_binary(id) do
    with {:ok, %URI{path: path}} <- URI.new(id),
         {:ok, _} <- @cachex.del(:web_resp_cache, path) do
      :ok
    else
      {:error, _} = error -> error
    end
  end

  defp invalidate_response(_id), do: :ok
end

# end of public_audience_withdrawal.ex
