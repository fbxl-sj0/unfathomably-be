# Pleroma: A lightweight social networking server
# Copyright (C) 2026 Unfathomably Authors
# SPDX-License-Identifier: AGPL-3.0-only
# File: inbox_recipient.ex
# Purpose: Keep a personal inbox bound to the local actor selected by its URL.
# Responsibilities: Trusted routing, durable identity and worker-time rechecks.
# Does not authenticate senders, choose signing keys or apply activity effects.

defmodule Pleroma.Web.ActivityPub.InboxRecipient do
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Utils

  @context_keys [:inbox_recipient_id, :inbox_recipient_ap_id]

  def resolve(%Plug.Conn{path_params: %{"nickname" => nickname}}) when is_binary(nickname) do
    case User.get_cached_by_nickname(nickname) do
      %User{local: true, is_active: true} = recipient -> {:ok, recipient}
      %User{local: true} -> {:error, :inactive_inbox_recipient}
      _ -> {:error, :not_found}
    end
  end

  def resolve(%Plug.Conn{path_params: %{"nickname" => _nickname}}),
    do: {:error, :not_found}

  def resolve(%Plug.Conn{}), do: {:ok, nil}

  def request_context(%Plug.Conn{assigns: %{inbox_recipient: %User{} = recipient}}) do
    %{inbox_recipient_id: recipient.id, inbox_recipient_ap_id: recipient.ap_id}
  end

  def request_context(%Plug.Conn{}), do: %{}

  # Only the internal request wrapper supplies these atom keys. A similarly
  # named field in the remote ActivityStreams JSON is not routing authority.
  def job_context(request) do
    request
    |> Map.take(@context_keys)
    |> Map.new(fn {key, value} -> {Atom.to_string(key), value} end)
  end

  def validate(args) do
    case recipient(args) do
      {:ok, recipient} ->
        if Map.get(args, "op") == "incoming_ap_doc" do
          validate_activity_target(recipient, Map.get(args, "params"))
        else
          :ok
        end

      error ->
        error
    end
  end

  # Origin verification can replace a forwarded wire document. Check the final
  # authenticated document's audience, then reuse normal personal-inbox
  # recipient splicing. A successful signature alone does not address an actor.
  def prepare(args, actor, params) do
    with {:ok, recipient} <- recipient(args) do
      addressed_params(recipient, actor, params)
    end
  end

  defp addressed_params(nil, _actor, params), do: {:ok, params}

  defp addressed_params(%User{} = recipient, actor, params) do
    with true <- Utils.recipient_in_message(recipient, actor, params),
         :ok <- validate_activity_target(recipient, params) do
      {:ok, Utils.maybe_splice_recipient(recipient.ap_id, params)}
    else
      false -> {:error, :inbox_recipient_not_addressed}
      error -> error
    end
  end

  defp validate_activity_target(nil, _params), do: :ok

  defp validate_activity_target(
         %User{} = recipient,
         %{"type" => "FeatureRequest", "object" => featured_actor}
       ) do
    validate_request_target(recipient, Utils.get_ap_id(featured_actor))
  end

  defp validate_activity_target(
         %User{} = recipient,
         %{"type" => "QuoteRequest", "object" => quoted_object_id}
       ) do
    with quoted_object_id when is_binary(quoted_object_id) <- Utils.get_ap_id(quoted_object_id),
         %Object{data: quoted_object} <- Object.get_by_ap_id(quoted_object_id) do
      validate_request_target(recipient, Utils.get_ap_id(quoted_object["actor"]))
    else
      _ -> {:error, :inbox_recipient_not_request_target}
    end
  end

  defp validate_activity_target(_recipient, _params), do: :ok

  defp validate_request_target(%User{ap_id: ap_id}, ap_id), do: :ok

  defp validate_request_target(%User{}, _target_actor),
    do: {:error, :inbox_recipient_not_request_target}

  defp recipient(%{"inbox_recipient_id" => id, "inbox_recipient_ap_id" => ap_id})
       when is_binary(ap_id) and ap_id != "" do
    # Never trust the request-time user cache after queue delay. Both immutable
    # identifiers must still name the same active local row; nickname reuse,
    # deactivation or actor replacement cannot fall back to the shared inbox.
    with {:ok, id} <- cast_recipient_id(id),
         %User{local: true, is_active: true, ap_id: ^ap_id} = recipient <- Repo.get(User, id) do
      {:ok, recipient}
    else
      _ -> {:error, :invalid_inbox_recipient}
    end
  end

  defp recipient(args) when is_map(args) do
    if Map.has_key?(args, "inbox_recipient_id") or Map.has_key?(args, "inbox_recipient_ap_id") do
      {:error, :invalid_inbox_recipient}
    else
      legacy_recipient(Map.get(args, "request_path"))
    end
  end

  defp recipient(_args), do: {:error, :invalid_inbox_recipient}

  # CompatType.cast/1 historically accepts values that its Base62 dumper
  # cannot encode. Reject malformed and oversized queue values before SQL,
  # without converting database or connection failures into terminal misses.
  defp cast_recipient_id(id) when is_binary(id) and byte_size(id) in 1..64 do
    type = User.__schema__(:type, :id)

    with {:ok, cast_id} <- Ecto.Type.cast(type, id),
         {:ok, _dumped} <- Ecto.Type.dump(type, cast_id) do
      {:ok, cast_id}
    else
      _ -> :error
    end
  rescue
    _error in [ArgumentError, FunctionClauseError] -> :error
  end

  defp cast_recipient_id(_id), do: :error

  # Already queued signature retries predate durable recipient metadata. Their
  # trusted request path can recover a personal role, but not an old identity.
  # Recheck ownership and final addressing rather than treating them as shared.
  defp legacy_recipient(path) when is_binary(path) do
    case String.split(path, "/") do
      ["", "users", nickname, "inbox"] -> legacy_personal_recipient(nickname)
      ["", "users" | _rest] -> {:error, :invalid_inbox_recipient}
      _ -> {:ok, nil}
    end
  end

  defp legacy_recipient(_path), do: {:ok, nil}

  defp legacy_personal_recipient(encoded_nickname) do
    nickname = URI.decode(encoded_nickname)

    if nickname != "" and String.valid?(nickname) do
      with {:ok, %User{} = user} <-
             resolve(%Plug.Conn{path_params: %{"nickname" => nickname}}) do
        recipient(%{"inbox_recipient_id" => user.id, "inbox_recipient_ap_id" => user.ap_id})
      else
        _ -> {:error, :invalid_inbox_recipient}
      end
    else
      {:error, :invalid_inbox_recipient}
    end
  end
end

# end of inbox_recipient.ex
