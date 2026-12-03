# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.QuotePolicyTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.QuotePolicy

  import Pleroma.Factory

  test "uses the following collection advertised by a remote actor" do
    following_address = "https://remote.example/collections/alice-follows"
    author = insert(:user, following_address: following_address)

    assert %{
             "canQuote" => %{"automaticApproval" => [^following_address]}
           } = QuotePolicy.build(author, "following")

    object = %Object{data: %{"actor" => author.ap_id}}

    assert QuotePolicy.name(
             %{"canQuote" => %{"automaticApproval" => [following_address]}},
             object
           ) == "following"
  end

  test "falls back to the conventional following collection for legacy actors" do
    author = insert(:user, following_address: nil)

    assert %{
             "canQuote" => %{"automaticApproval" => [following_address]}
           } = QuotePolicy.build(author, "following")

    assert following_address == author.ap_id <> "/following"
  end

  test "malformed explicit quote rules deny safely instead of becoming legacy permission" do
    author = insert(:user)
    viewer = insert(:user)

    for rules <- [nil, false, "public", [], ["public"], 7] do
      policy = %{"canQuote" => rules}
      object = public_object(author, policy)

      assert QuotePolicy.name(policy, object) == "nobody"
      assert QuotePolicy.decision(object, viewer) == :denied
      assert QuotePolicy.decision(object, nil) == :denied
    end
  end

  test "an explicit policy without quote rules is not a legacy policy" do
    author = insert(:user)
    viewer = insert(:user)
    object = public_object(author, %{})

    assert QuotePolicy.name(%{}, object) == "nobody"
    assert QuotePolicy.decision(object, viewer) == :denied
  end

  test "valid public and manual policies keep their existing decisions" do
    author = insert(:user)
    viewer = insert(:user)

    for {name, decision} <- [{"public", :automatic}, {"manual", :manual}] do
      policy = QuotePolicy.build(author, name)
      object = public_object(author, policy)

      assert QuotePolicy.name(policy, object) == name
      assert QuotePolicy.decision(object, viewer) == decision
      assert QuotePolicy.decision(object, nil) == decision
    end
  end

  test "a genuinely missing policy preserves public legacy quoting" do
    author = insert(:user)
    viewer = insert(:user)
    object = public_object(author, nil)

    assert QuotePolicy.name(nil, object) == "legacy"
    assert QuotePolicy.decision(object, viewer) == :automatic
    assert QuotePolicy.decision(object, nil) == :automatic
  end

  test "allows an author to quote their own post when external quotes are closed" do
    author = insert(:user)
    object = public_object(author, %{})

    assert QuotePolicy.decision(object, author) == :automatic
  end

  defp public_object(author, policy) do
    %Object{
      data: %{
        "type" => "Note",
        "actor" => author.ap_id,
        "to" => ["https://www.w3.org/ns/activitystreams#Public"],
        "cc" => [],
        "interactionPolicy" => policy
      }
    }
  end
end

# end of quote_policy_test.exs
