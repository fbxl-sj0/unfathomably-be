# Project: Unfathomably ActivityPub federation
# File: poll_vote_wire.ex
# Purpose: Serialize local poll votes in the interoperable ActivityPub form.
# Responsibilities: Convert the stored Answer representation on outbound Create activities.
# This file intentionally does not alter stored activities or incoming votes.

defmodule Pleroma.Web.ActivityPub.PollVoteWire do
  @moduledoc """
  Converts locally stored poll votes to the ActivityStreams wire representation.

  The database uses `Answer` for poll accounting. Mastodon and WAFRN exchange
  poll votes as a `Create` activity containing a `Note` with `name` and
  `inReplyTo`. Conversion happens on the delivery copy, not the stored activity.
  """

  @spec prepare(map()) :: map()
  def prepare(
        %{
          "type" => "Create",
          "object" =>
            %{
              "type" => "Answer",
              "name" => name,
              "inReplyTo" => parent_id
            } = answer
        } = activity
      )
      when is_binary(name) and byte_size(name) > 0 and is_binary(parent_id) and
             byte_size(parent_id) > 0 do
    Map.put(activity, "object", Map.put(answer, "type", "Note"))
  end

  def prepare(activity), do: activity
end

# end of poll_vote_wire.ex
