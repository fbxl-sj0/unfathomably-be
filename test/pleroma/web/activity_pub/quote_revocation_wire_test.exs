# Pleroma: A lightweight social networking server
# Copyright (C) 2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: quote_revocation_wire_test.exs
# Purpose: Protect the privacy of outgoing quote-authorization revocations.
# Responsibilities: Check wire minimization and preservation of internal data.
# This file does not test inbox authentication or remote revocation forwarding.

defmodule Pleroma.Web.ActivityPub.QuoteRevocationWireTest do
  use Pleroma.DataCase

  alias Pleroma.Web.ActivityPub.Transmogrifier

  test "authorization Deletes publish only the stamp URI without mutating internal context" do
    authorization = %{
      "id" => "https://author.example/authorizations/1",
      "type" => "QuoteAuthorization",
      "attributedTo" => "https://author.example/users/author",
      "interactingObject" => "https://quoter.example/private/quote",
      "interactionTarget" => "https://author.example/private/target"
    }

    activity = %{
      "id" => "https://author.example/activities/revoke",
      "type" => "Delete",
      "actor" => authorization["attributedTo"],
      "object" => authorization,
      "to" => ["https://quoter.example/users/quoter"],
      "cc" => [],
      "bcc" => ["https://author.example/users/hidden"]
    }

    assert {:ok, outgoing} = Transmogrifier.prepare_outgoing(activity)
    assert outgoing["object"] == authorization["id"]
    assert outgoing["actor"] == activity["actor"]
    assert outgoing["to"] == activity["to"]
    refute Map.has_key?(outgoing, "bcc")
    refute Jason.encode!(outgoing) =~ authorization["interactingObject"]
    refute Jason.encode!(outgoing) =~ authorization["interactionTarget"]
    assert activity["object"] == authorization
  end

  test "ordinary Tombstone Deletes retain their object representation" do
    tombstone = %{"type" => "Tombstone", "id" => "https://author.example/posts/deleted"}

    activity = %{
      "id" => "https://author.example/activities/delete",
      "type" => "Delete",
      "actor" => "https://author.example/users/author",
      "object" => tombstone,
      "to" => [],
      "cc" => []
    }

    assert {:ok, outgoing} = Transmogrifier.prepare_outgoing(activity)
    assert outgoing["object"] == tombstone
  end
end

# end of quote_revocation_wire_test.exs
