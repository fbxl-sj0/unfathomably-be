# Unfathomably BE - group_moderation_collection_test.exs
# Verifies bounded moderator collections at the group's advertised origin.
# Does not authenticate transport or authorize unrelated targets.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.GroupModerationCollectionTest do
  use Pleroma.DataCase, async: true

  import Pleroma.Factory

  alias Pleroma.Web.ActivityPub.GroupModerationAuthority

  defp fixture(collection_override \\ nil) do
    suffix = Ecto.UUID.generate()
    group = "https://forum.example/c/" <> suffix
    actor = "https://forum.example/u/" <> suffix
    collection = collection_override || group <> "/moderators"

    insert(:user, local: false, ap_id: actor)

    insert(:user,
      local: false,
      actor_type: "Group",
      ap_id: group,
      attributed_to_address: collection
    )

    {group, actor, collection}
  end

  test "accepts identified collections containing actor URIs" do
    {group, actor, collection} = fixture()

    assert GroupModerationAuthority.moderator?(group, actor, fn ^collection ->
             {:ok, %{"id" => collection, "type" => "Collection", "items" => [actor]}}
           end)
  end

  test "the real collection fetcher accepts an idless moderator response" do
    clear_config([:instance, :federating], true)
    {group, actor, collection} = fixture()

    Tesla.Mock.mock(fn %{method: :get, url: ^collection} ->
      %Tesla.Env{
        status: 200,
        headers: [{"content-type", "application/activity+json"}],
        body:
          Jason.encode!(%{
            "type" => "OrderedCollection",
            "orderedItems" => [%{"id" => actor, "type" => "Person"}]
          })
      }
    end)

    assert GroupModerationAuthority.moderator?(group, actor)
  end

  test "accepts idless ordered collections containing inline actors" do
    {group, actor, collection} = fixture()

    assert GroupModerationAuthority.moderator?(group, actor, fn ^collection ->
             {:ok,
              %{
                "type" => "OrderedCollection",
                "orderedItems" => [%{"id" => actor, "type" => "Person"}]
              }}
           end)
  end

  test "rejects a conflicting explicit collection identifier" do
    {group, actor, collection} = fixture()

    refute GroupModerationAuthority.moderator?(group, actor, fn ^collection ->
             {:ok,
              %{
                "id" => "https://elsewhere.example/moderators",
                "type" => "Collection",
                "items" => [actor]
              }}
           end)
  end

  test "never fetches a foreign advertised endpoint" do
    {group, actor, _collection} = fixture("https://elsewhere.example/moderators")

    refute GroupModerationAuthority.moderator?(group, actor, fn _ ->
             flunk("a foreign moderator endpoint must not be fetched")
           end)
  end

  test "actor URL aliases and malformed members do not establish membership" do
    {group, actor, collection} = fixture()

    refute GroupModerationAuthority.moderator?(group, actor, fn ^collection ->
             {:ok, %{"type" => "Collection", "items" => [%{"url" => actor}, nil, 12]}}
           end)
  end

  test "inline matching actors do not bypass the 200-member bound" do
    {group, actor, collection} = fixture()
    items = [%{"id" => actor} | List.duplicate("https://forum.example/u/other", 200)]

    refute GroupModerationAuthority.moderator?(group, actor, fn ^collection ->
             {:ok, %{"type" => "Collection", "items" => items}}
           end)
  end

  test "collection pages do not silently become authoritative roots" do
    {group, actor, collection} = fixture()

    refute GroupModerationAuthority.moderator?(group, actor, fn ^collection ->
             {:ok, %{"type" => "OrderedCollectionPage", "orderedItems" => [actor]}}
           end)
  end

  test "missing membership and malformed item arrays fail closed" do
    {group, actor, collection} = fixture()

    for items <- [[], nil, %{"id" => actor}, ["https://forum.example/u/other"]] do
      refute GroupModerationAuthority.moderator?(group, actor, fn ^collection ->
               {:ok, %{"type" => "Collection", "items" => items}}
             end)
    end
  end
end

# end of group_moderation_collection_test.exs
