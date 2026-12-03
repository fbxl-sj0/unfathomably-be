# Project: Unfathomably ActivityPub collection and identifier contracts
# File: collection_identity_contract_test.exs
# Purpose: Keep exact HTTP identity and complete/unknown/private counts distinct.
# Responsibilities: Raw IDs, unsupported portable IDs, collection totals and discovery misses.
# Excludes: Portable DID verification, gateway authorization and peer-wire claims.
defmodule Pleroma.Web.ActivityPub.CollectionIdentityContractTest do
  use Pleroma.Web.ConnCase, async: true

  import Pleroma.Factory

  alias Pleroma.EctoType.ActivityPub.ObjectValidators.ObjectID
  alias Pleroma.Web.ActivityPub.CollectionViewHelper
  alias Pleroma.Web.ActivityPub.UserView

  @iri "https://social.example/users/owner/outbox"

  for path <- [
        "/a/../b",
        "/a/./b",
        "/a/%2e%2e/b",
        "/a/%252e/b",
        "/a\\b",
        "/.well-known/apgateway/did:key:z6Mkabc/a/../b",
        "/x?",
        "/x#"
      ] do
    test "HTTP identity #{inspect(path)} is preserved, not portable-normalized" do
      raw = "https://example.org" <> unquote(path)
      assert ObjectID.cast(raw) == {:ok, raw}
      assert ObjectID.cast(%{"id" => raw}) == {:ok, raw}
    end
  end

  for scheme <- ["ap", "ap+ef61"], path <- ["/objects/1", "/a/../b", "/a/%2e/b"] do
    test "unsupported portable identity #{scheme} #{path} is not accepted as HTTP authority" do
      assert ObjectID.cast(unquote(scheme) <> "://did:key:z6Mkabc" <> unquote(path)) == :error
    end
  end

  for relative <- ["child", "../actor", "/.well-known/apgateway/did:key:z6Mkabc/actor"] do
    test "relative identity #{relative} is not resolved against an invented base" do
      assert ObjectID.cast(unquote(relative)) == :error
    end
  end

  for control <- [" ", "\t", "\r", "\n", <<0>>, <<127>>] do
    test "identifier control #{inspect(control)} is rejected rather than normalized" do
      assert ObjectID.cast("https://example.org/a" <> unquote(control) <> "b") == :error
    end
  end

  test "a known empty collection has an explicit zero total" do
    root = UserView.render("activity_collection.json", %{iri: @iri, total_items: 0})
    assert root["id"] == @iri
    assert root["type"] == "OrderedCollection"
    assert root["totalItems"] == 0
    assert root["first"] == @iri <> "?page=true"
  end

  for total <- [nil, -1, "0", true] do
    test "unknown or invalid total #{inspect(total)} is not fabricated from an empty page" do
      root =
        UserView.render("activity_collection.json", %{iri: @iri, total_items: unquote(total)})

      page =
        UserView.render("activity_collection_page.json", %{
          iri: @iri,
          activities: [],
          pagination: %{"id" => @iri <> "?page=true"},
          total_items: unquote(total)
        })

      refute Map.has_key?(root, "totalItems")
      refute Map.has_key?(page, "totalItems")
      assert page["partOf"] == @iri
      assert page["orderedItems"] == []
    end
  end

  for total <- [0, 17] do
    test "an empty page preserves its known overall total #{total}" do
      page =
        UserView.render("activity_collection_page.json", %{
          iri: @iri,
          activities: [],
          pagination: %{"id" => @iri <> "?page=true"},
          total_items: unquote(total)
        })

      assert page["totalItems"] == unquote(total)
      assert page["orderedItems"] == []
    end
  end

  for total <- [nil, -1, "0", true, %{}] do
    test "offset helper uses the complete collection for unknown counter #{inspect(total)}" do
      users = Enum.map(1..25, &%Pleroma.User{ap_id: "https://example.org/users/#{&1}"})

      page =
        CollectionViewHelper.collection_page_offset(
          users,
          @iri,
          3,
          true,
          unquote(Macro.escape(total))
        )

      assert page["totalItems"] == 25
      assert length(page["orderedItems"]) == 5
      refute Map.has_key?(page, "next")
    end
  end

  test "a hidden explicit zero is not replaced by a collection's private length" do
    users = [%Pleroma.User{ap_id: "https://example.org/users/private"}]
    page = CollectionViewHelper.collection_page_offset(users, @iri, 1, false, 0)
    assert page["totalItems"] == 0
    assert page["orderedItems"] == []
    refute Map.has_key?(page, "next")
  end

  for collection <- ["followers", "following"] do
    test "hidden #{collection} totals remain unknown to visitors but visible to their owner" do
      user =
        insert(:user,
          hide_followers: true,
          hide_followers_count: true,
          hide_follows: true,
          hide_follows_count: true
        )

      template = unquote(collection) <> ".json"
      visitor = UserView.render(template, %{user: user})
      owner = UserView.render(template, %{user: user, for: user})
      refute Map.has_key?(visitor, "totalItems")
      assert visitor["results"] == []
      assert owner["totalItems"] == 0
    end
  end

  test "unsupported portable discovery is an honest 404, not a frontend success", %{conn: conn} do
    response = get(conn, "/.well-known/apgateway/did:key:z6Mkabc/actor")
    assert response.status == 404
    refute response.resp_body =~ "<html"
  end
end

# end of collection_identity_contract_test.exs
