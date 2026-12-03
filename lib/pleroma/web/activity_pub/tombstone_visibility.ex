# Project: Unfathomably ActivityPub deletion privacy
# File: tombstone_visibility.ex
# Purpose: Authorize deletion acknowledgements using a post's retained audience.
# Responsibilities: Reuse the ordinary visibility rules without reviving content.
# Does not make Tombstones visible in timelines, render them or hydrate objects.

defmodule Pleroma.Web.ActivityPub.TombstoneVisibility do
  @moduledoc false

  alias Pleroma.Object
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Visibility

  @spec visible_for_user?(Object.t(), User.t() | nil) :: boolean()
  def visible_for_user?(
        %Object{data: %{"type" => "Tombstone", "formerType" => former_type} = data} = object,
        user
      )
      when is_binary(former_type) and former_type not in ["", "Tombstone"] do
    # General visibility deliberately rejects Tombstones. Substitute the former
    # type only for this access decision, never in storage or an API timeline.
    # Legacy records with no audience are not evidence of a public deletion.
    former_object = %{object | data: Map.put(data, "type", former_type)}
    Visibility.visible_for_user?(former_object, user)
  end

  def visible_for_user?(_, _), do: false
end

# end of tombstone_visibility.ex
