# Project: Unfathomably BE
# File: inbox_recipient_target_test.exs
# Purpose: Keep ActivityPub consent requests bound to their personal inbox actor.
# Responsibilities: Cover quote and featuring requests on personal and shared inboxes.
# This file does not exercise HTTP signatures or send outbound federation.

defmodule Pleroma.Web.ActivityPub.InboxRecipientTargetTest do
  use Pleroma.DataCase

  import Pleroma.Factory

  alias Pleroma.Web.ActivityPub.InboxRecipient

  test "FeatureRequest is only handled by the actor it names" do
    featured = insert(:user)
    other = insert(:user)

    request = %{
      "id" => "https://remote.example/requests/feature-1",
      "type" => "FeatureRequest",
      "object" => featured.ap_id,
      "instrument" => "https://remote.example/collections/1"
    }

    assert :ok = InboxRecipient.validate(job_args(featured, request))

    assert {:error, :inbox_recipient_not_request_target} =
             InboxRecipient.validate(job_args(other, request))
  end

  test "QuoteRequest is only handled by the author of its target object" do
    author = insert(:user)
    other = insert(:user)
    quoted_object = insert(:note, user: author)

    request = %{
      "id" => "https://remote.example/requests/quote-1",
      "type" => "QuoteRequest",
      "object" => quoted_object.data["id"],
      "instrument" => "https://remote.example/quotes/1"
    }

    assert :ok = InboxRecipient.validate(job_args(author, request))

    assert {:error, :inbox_recipient_not_request_target} =
             InboxRecipient.validate(job_args(other, request))
  end

  test "shared inbox requests retain their object-authorized behavior" do
    featured = insert(:user)

    request = %{
      "id" => "https://remote.example/requests/feature-2",
      "type" => "FeatureRequest",
      "object" => featured.ap_id,
      "instrument" => "https://remote.example/collections/2"
    }

    args = %{"op" => "incoming_ap_doc", "params" => request, "request_path" => "/inbox"}

    assert :ok = InboxRecipient.validate(args)
  end

  test "signature retries apply the target check to the verified document" do
    featured = insert(:user)
    other = insert(:user)
    requester = insert(:user, local: false)

    request = %{
      "id" => "https://remote.example/requests/feature-3",
      "type" => "FeatureRequest",
      "actor" => requester.ap_id,
      "object" => featured.ap_id,
      "instrument" => "https://remote.example/collections/3",
      "to" => [other.ap_id]
    }

    context =
      InboxRecipient.job_context(%{
        inbox_recipient_id: other.id,
        inbox_recipient_ap_id: other.ap_id
      })

    assert {:error, :inbox_recipient_not_request_target} =
             InboxRecipient.prepare(context, requester, request)
  end

  defp job_args(recipient, params) do
    context =
      InboxRecipient.job_context(%{
        inbox_recipient_id: recipient.id,
        inbox_recipient_ap_id: recipient.ap_id
      })

    Map.merge(%{"op" => "incoming_ap_doc", "params" => params}, context)
  end
end

# end of inbox_recipient_target_test.exs
