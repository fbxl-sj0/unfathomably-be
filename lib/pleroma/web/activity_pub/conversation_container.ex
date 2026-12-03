# Unfathomably: ActivityPub conversation-container delivery
#
# File: conversation_container.ex
#
# Validate public group-owned conversation Add envelopes and normalize their
# delivery semantics. This module does not trust forwarded authors, fetch
# objects, change collection membership, or grant moderation permissions.

defmodule Pleroma.Web.ActivityPub.ConversationContainer do
  alias Pleroma.User

  require Pleroma.Constants

  def to_announce(
        %{
          "id" => id,
          "actor" => actor_id,
          "context" => context,
          "target" => %{"id" => target_id, "type" => type, "attributedTo" => owner},
          "object" => %{"type" => activity_type}
        } = activity
      )
      when type in ["Collection", "OrderedCollection"] and
             activity_type in ["Create", "Update"] and is_binary(actor_id) and
             is_binary(target_id) do
    with true <- owner == actor_id and context == target_id,
         true <- same_origin?(id, actor_id) and same_origin?(target_id, actor_id),
         true <- public?(activity),
         %User{actor_type: "Group", local: false, is_active: true} = group <-
           User.get_cached_by_ap_id(actor_id),
         false <-
           target_id in [
             group.featured_address,
             group.attributed_to_address,
             group.follower_address,
             group.following_address
           ] do
      {:ok, activity |> Map.put("type", "Announce") |> Map.delete("target")}
    else
      _ -> {:error, {:reject, :invalid_conversation_container}}
    end
  end

  def to_announce(_activity), do: {:error, {:reject, :invalid_conversation_container}}

  defp public?(activity) do
    Pleroma.Constants.as_public() in (List.wrap(activity["to"]) ++ List.wrap(activity["cc"]))
  end

  defp same_origin?(left, right) when is_binary(left) and is_binary(right) do
    with %URI{scheme: scheme, host: host, userinfo: nil, port: port} <- URI.parse(left),
         true <- scheme in ["http", "https"] and is_binary(host) and host != "",
         %URI{scheme: ^scheme, host: other_host, userinfo: nil, port: ^port} <-
           URI.parse(right),
         true <- is_binary(other_host) do
      String.downcase(host) == String.downcase(other_host)
    else
      _ -> false
    end
  rescue
    URI.Error -> false
  end

  defp same_origin?(_left, _right), do: false
end

# end of conversation_container.ex
