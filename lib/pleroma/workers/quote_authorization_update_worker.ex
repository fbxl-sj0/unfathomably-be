# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.QuoteAuthorizationUpdateWorker do
  @moduledoc """
  Federates changes to a local quote's approval without deleting the quote.

  The quote may already have reached followers while approval was pending.
  FEP-044f asks its author to send an Update carrying quoteAuthorization once
  approval arrives, and an Update without the stamp when approval is withdrawn.
  The grant row remains locked through publication so a concurrent revocation
  cannot be overwritten by an approval worker's stale snapshot.
  """

  use Oban.Worker,
    queue: "federator_outgoing",
    max_attempts: 5,
    unique: [period: :infinity, states: :incomplete]

  alias Pleroma.Object
  alias Pleroma.QuoteAuthorization
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Builder
  alias Pleroma.Web.ActivityPub.Pipeline

  import Ecto.Query, only: [from: 2]

  def enqueue(quote_object_id, authorization)
      when is_integer(quote_object_id) and is_binary(authorization) do
    %{"quote_object_id" => quote_object_id, "authorization" => authorization}
    |> new(schedule_in: 2)
    |> Oban.insert()
  end

  def enqueue(_quote_object_id, _authorization), do: {:error, :invalid_quote_update}

  def enqueue_withdrawal(quote_object_id, state)
      when is_integer(quote_object_id) and state in ~w[rejected revoked] do
    %{"quote_object_id" => quote_object_id, "withdrawn_state" => state}
    |> new(schedule_in: 2)
    |> Oban.insert()
  end

  def enqueue_withdrawal(_quote_object_id, _state), do: {:error, :invalid_quote_update}

  @impl Oban.Worker
  def perform(%Oban.Job{
        args: %{"quote_object_id" => id, "authorization" => authorization},
        inserted_at: inserted_at
      })
      when is_integer(id) and is_binary(authorization) do
    with_locked_quote(id, fn
      %QuoteAuthorization{
        local: true,
        state: "accepted",
        authorization_ap_id: ^authorization,
        quote_actor: quote_actor
      } ->
        with %Object{data: %{"quoteAuthorization" => ^authorization}} = object <-
               Repo.get(Object, id),
             true <- object.data["actor"] == quote_actor,
             %User{local: true} = actor <- User.get_cached_by_ap_id(quote_actor) do
          publish_update(actor, object, inserted_at)
        else
          _ -> {:error, :quote_update_target_unavailable}
        end

      _ ->
        :discard
    end)
  end

  def perform(%Oban.Job{
        args: %{"quote_object_id" => id, "withdrawn_state" => state},
        inserted_at: inserted_at
      })
      when is_integer(id) and state in ~w[rejected revoked] do
    with_locked_quote(id, fn
      %QuoteAuthorization{
        local: true,
        state: ^state,
        authorization_ap_id: nil,
        quote_actor: quote_actor
      } = record ->
        with %Object{data: %{"quoteState" => ^state}} = object <- Repo.get(Object, id),
             true <- is_nil(object.data["quoteAuthorization"]),
             true <- object.data["actor"] == quote_actor,
             %Object{data: %{"id" => target}} <- Repo.get(Object, record.quoted_object_id),
             true <- object.data["quoteUrl"] == target,
             %User{local: true} = actor <- User.get_cached_by_ap_id(quote_actor) do
          publish_update(actor, object, inserted_at)
        else
          _ -> :discard
        end

      _ ->
        :discard
    end)
  end

  def perform(%Oban.Job{}), do: :discard

  defp with_locked_quote(id, operation) do
    result =
      Repo.transaction(fn ->
        # Match ordinary user-update ordering before holding the grant lock.
        # The pipeline may acquire this object lock again in the same transaction.
        object = Repo.one(from(o in Object, where: o.id == ^id, lock: "FOR UPDATE"))

        record =
          Repo.one(
            from(q in QuoteAuthorization,
              where: q.quote_object_id == ^id,
              lock: "FOR UPDATE"
            )
          )

        case if(object, do: operation.(record), else: :discard) do
          {:error, reason} -> Repo.rollback(reason)
          value -> value
        end
      end)

    case result do
      {:ok, value} -> value
      {:error, reason} -> {:error, reason}
    end
  end

  defp publish_update(actor, object, inserted_at) do
    updated_at =
      case inserted_at do
        %DateTime{} = value -> DateTime.add(value, 1, :microsecond)
        _ -> DateTime.utc_now()
      end

    if superseded_by_edit?(object.data["updated"], updated_at) do
      :ok
    else
      data = Map.put(object.data, "updated", DateTime.to_iso8601(updated_at))

      with {:ok, update_data, _meta} <- Builder.update(actor, data),
           {:ok, _activity, _meta} <-
             Pipeline.common_pipeline(update_data, local: true, quote_grant_update: true) do
        :ok
      end
    end
  end

  # A newer user edit already sent the current object, including its approval.
  defp superseded_by_edit?(value, updated_at) when is_binary(value) do
    case DateTime.from_iso8601(value) do
      {:ok, existing, _offset} -> DateTime.compare(existing, updated_at) == :gt
      _ -> false
    end
  end

  defp superseded_by_edit?(_value, _updated_at), do: false
end

# end of quote_authorization_update_worker.ex
