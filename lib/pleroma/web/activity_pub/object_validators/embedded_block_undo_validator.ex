# Project: Unfathomably ActivityPub validation
# File: embedded_block_undo_validator.ex
# Purpose: Validate a remote Undo when only its embedded Block survives.
# Owns actor, origin and local-target binding, not persistence or side effects.

defmodule Pleroma.Web.ActivityPub.ObjectValidators.EmbeddedBlockUndoValidator do
  import Ecto.Changeset

  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ObjectValidator
  alias Pleroma.Web.ActivityPub.ObjectValidators.BlockValidator
  alias Pleroma.Web.ActivityPub.ObjectValidators.UndoValidator

  def validate(%{"type" => "Undo", "object" => %{"type" => "Block"} = block} = data) do
    # A repaired relationship deliberately has no fabricated Block activity.
    # Validate the complete embedded statement instead of granting authority
    # from an opaque missing ID or trusting a supplied target alone.
    with {:ok, undo} <-
           data
           |> UndoValidator.cast_data()
           |> validate_inclusion(:type, ["Undo"])
           |> validate_required([:id, :type, :actor, :object, :to, :cc])
           |> apply_action(:insert),
         {:ok, block} <- block |> BlockValidator.cast_and_validate() |> apply_action(:insert),
         true <- undo.actor == block.actor and undo.object == block.id,
         true <- is_nil(block.target),
         %User{local: false, is_active: true} <- User.get_cached_by_ap_id(undo.actor),
         %User{local: true} <- User.get_cached_by_ap_id(block.object),
         source_origin when not is_nil(source_origin) <- origin(undo.actor),
         ^source_origin <- origin(undo.id),
         ^source_origin <- origin(block.id) do
      {:ok, ObjectValidator.stringify_keys(undo), ObjectValidator.stringify_keys(block)}
    else
      _ -> {:error, :invalid_embedded_block_undo}
    end
  end

  def validate(_data), do: {:error, :invalid_embedded_block_undo}

  # Fragments are valid activity identifiers, but cannot change the server
  # entitled to speak for the actor. Scheme and effective port remain bound.
  defp origin(id) when is_binary(id) do
    case URI.new(id) do
      {:ok, %URI{scheme: scheme, host: host, port: port, userinfo: nil}}
      when scheme in ["http", "https"] and is_binary(host) and host != "" ->
        {scheme, String.downcase(host), port}

      _ ->
        nil
    end
  end

  defp origin(_id), do: nil
end

# end of embedded_block_undo_validator.ex
