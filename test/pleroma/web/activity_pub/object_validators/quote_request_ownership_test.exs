# Project: Unfathomably BE
# File: quote_request_ownership_test.exs
# Purpose: Protect QuoteRequest acceptance from mismatched remote instrument IDs.
# Responsibilities: Exercise canonical object identity checks for fetched quote posts.
# This file intentionally does NOT contain quote authorization side effects or HTTP transport.

defmodule Pleroma.Web.ActivityPub.ObjectValidators.QuoteRequestOwnershipTest do
  use Pleroma.DataCase

  import Mock
  import Pleroma.Factory

  alias Pleroma.Object
  alias Pleroma.Object.Fetcher
  alias Pleroma.Web.ActivityPub.ObjectValidators.QuoteRequestValidator

  test "rejects a fetched quote object whose canonical ID differs from the instrument" do
    requester = insert(:user, local: false)
    recipient = insert(:user, local: false)
    quoted_object = insert(:note, user: recipient)
    instrument_uri = requester.ap_id <> "/posts/quote-alias"

    fetched_quote = %Object{
      data: %{
        "id" => requester.ap_id <> "/posts/canonical-quote",
        "type" => "Note",
        "actor" => requester.ap_id,
        "attributedTo" => requester.ap_id,
        "quoteUrl" => quoted_object.data["id"]
      }
    }

    request = %{
      "id" => requester.ap_id <> "/activities/quote-request",
      "type" => "QuoteRequest",
      "actor" => requester.ap_id,
      "object" => quoted_object.data["id"],
      "instrument" => instrument_uri,
      "to" => [recipient.ap_id]
    }

    with_mock Fetcher, fetch_object_from_id: fn _uri -> {:ok, fetched_quote} end do
      changeset = QuoteRequestValidator.cast_and_validate(request)
      refute changeset.valid?
    end
  end

  test "rejects a fetched quote object attributed to a different actor" do
    requester = insert(:user, local: false)
    recipient = insert(:user, local: false)
    quoted_object = insert(:note, user: recipient)
    instrument_uri = requester.ap_id <> "/posts/quote"

    fetched_quote = %Object{
      data: %{
        "id" => instrument_uri,
        "type" => "Note",
        "actor" => requester.ap_id,
        "attributedTo" => recipient.ap_id,
        "quoteUrl" => quoted_object.data["id"]
      }
    }

    request = %{
      "id" => requester.ap_id <> "/activities/quote-request",
      "type" => "QuoteRequest",
      "actor" => requester.ap_id,
      "object" => quoted_object.data["id"],
      "instrument" => instrument_uri,
      "to" => [recipient.ap_id]
    }

    with_mock Fetcher, fetch_object_from_id: fn _uri -> {:ok, fetched_quote} end do
      changeset = QuoteRequestValidator.cast_and_validate(request)
      refute changeset.valid?
    end
  end

  test "accepts a quote object co-authored by the requesting actor" do
    requester = insert(:user, local: false)
    coauthor = insert(:user, local: false)
    recipient = insert(:user, local: false)
    quoted_object = insert(:note, user: recipient)
    instrument_uri = requester.ap_id <> "/posts/quote"

    fetched_quote = %Object{
      data: %{
        "id" => instrument_uri,
        "type" => "Note",
        "actor" => requester.ap_id,
        "attributedTo" => [coauthor.ap_id, requester.ap_id],
        "quoteUrl" => quoted_object.data["id"]
      }
    }

    request = %{
      "id" => requester.ap_id <> "/activities/quote-request",
      "type" => "QuoteRequest",
      "actor" => requester.ap_id,
      "object" => quoted_object.data["id"],
      "instrument" => instrument_uri,
      "to" => [recipient.ap_id]
    }

    with_mock Fetcher, fetch_object_from_id: fn _uri -> {:ok, fetched_quote} end do
      changeset = QuoteRequestValidator.cast_and_validate(request)
      assert changeset.valid?
    end
  end
end

# end of quote_request_ownership_test.exs
