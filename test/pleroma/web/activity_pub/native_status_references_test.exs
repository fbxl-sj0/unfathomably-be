# Unfathomably native status-reference tests
# ------------------------------------------
# File: native_status_references_test.exs
# Purpose: Keep discovery fallback and social controls inside known permissions.
# Responsibilities: Exercise local visibility, blocks, readiness and wire-key replacement.
# This file does not contact providers, fetch missing actors or mutate production data.

defmodule Pleroma.Web.ActivityPub.NativeStatusReferencesTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory
  import Tesla.Mock

  alias Ecto.Changeset
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.NativeDiscovery

  @public "https://www.w3.org/ns/activitystreams#Public"

  setup do
    mock(fn request -> flunk("status association must not fetch remote data: #{request.url}") end)
    :ok
  end

  test "public cached posts receive authoritative current and revision IDs" do
    %{item: item, activity: activity} = publication()
    assert %{items: [result]} = associate(item)
    assert result.current_status_id == to_string(activity.id)
    assert result.status_id == result.current_status_id
    assert result.revision_status_id == result.current_status_id
    assert result.canonical_object_url == item.activitypub_url
  end

  @tag :native_discovery_baseline
  test "an inaccessible cached post cannot reappear as a native fallback card" do
    recipient = insert(:user)
    outsider = insert(:user)
    %{item: item} = publication(to: [recipient.ap_id])
    assert %{items: []} = associate(item, outsider)
  end

  test "a directly addressed reader retains the same private post" do
    recipient = insert(:user)
    %{item: item, activity: activity} = publication(to: [recipient.ap_id])
    assert %{items: [result]} = associate(item, recipient)
    assert result.current_status_id == to_string(activity.id)
    assert %{items: []} = associate(item)
  end

  @tag :native_discovery_baseline
  test "a blocked author cannot reappear through native discovery details" do
    reader = insert(:user)
    %{item: item, author: author} = publication()
    User.block(reader, author)
    assert User.blocks?(reader, author)
    assert %{items: []} = associate(item, reader)
  end

  test "domain blocks are applied to known publication authors" do
    reader = insert(:user, domain_blocks: ["source.example"])
    author = insert(:user, local: false, ap_id: "https://source.example/users/author")
    %{item: item} = publication(author: author)
    assert %{items: []} = associate(item, reader)
  end

  test "the existing followed-domain exception is retained" do
    reader = insert(:user, domain_blocks: ["source.example"])
    author = insert(:user, local: false, ap_id: "https://source.example/users/author")
    User.follow(reader, author)
    assert User.following?(reader, author)
    %{item: item, activity: activity} = publication(author: author)
    assert %{items: [%{current_status_id: id}]} = associate(item, reader)
    assert id == to_string(activity.id)
  end

  test "inactive authors do not acquire discovery social controls or fallback cards" do
    author = insert(:user, local: false, is_active: false)
    %{item: item} = publication(author: author)
    assert %{items: []} = associate(item, insert(:user))
  end

  test "invisible authors do not acquire discovery cards" do
    author = insert(:user, local: false, invisible: true)
    %{item: item} = publication(author: author)
    assert %{items: []} = associate(item, insert(:user))
  end

  test "missing actors retain public metadata without advertising a broken local status" do
    %{item: item, author: author} = publication()
    Repo.delete!(author)
    assert %{items: [result]} = associate(item)
    assert result.title == item.title
    refute Map.has_key?(result, :current_status_id)
    refute Map.has_key?(result, :status_id)
  end

  test "cached Tombstones are excluded even without a Create envelope" do
    url = "https://source.example/objects/deleted"
    insert(:note, data: %{"id" => url, "type" => "Tombstone"})
    assert %{items: []} = associate(%{id: "catalog:deleted", url: url, title: "Old item"})
  end

  test "an object that becomes a Tombstone cannot keep its cached social reference" do
    %{item: item, object: object} = publication()

    object
    |> Changeset.change(%{data: %{"id" => item.activitypub_url, "type" => "Tombstone"}})
    |> Repo.update!()

    assert %{items: []} = associate(item)
  end

  @tag :native_discovery_baseline
  test "unknown catalogue records cannot supply their own local status IDs" do
    item = %{
      id: "catalog:unknown",
      title: "Standalone book",
      url: "https://catalog.example/book/one",
      status_id: "forged",
      current_status_id: "forged",
      revision_status_id: "forged"
    }

    assert %{items: [result]} = associate(item)
    assert result.title == item.title
    refute Map.has_key?(result, :status_id)
    refute Map.has_key?(result, :current_status_id)
    refute Map.has_key?(result, :revision_status_id)
  end

  @tag :native_discovery_baseline
  test "provider string IDs cannot override authoritative IDs in encoded JSON" do
    %{item: item, activity: activity} = publication()
    item = Map.put(item, "current_status_id", "forged")
    %{items: [result]} = associate(item)
    assert Jason.decode!(Jason.encode!(result))["current_status_id"] == to_string(activity.id)
    refute Map.has_key?(result, "current_status_id")
  end

  test "string envelope and item keys retain visible metadata and verified identities" do
    %{item: item, activity: activity} = publication()
    item = Map.new(item, fn {key, value} -> {Atom.to_string(key), value} end)
    result = NativeDiscovery.attach_local_status_ids(%{"items" => [item], "total" => 17})
    assert result["total"] == 17
    assert [visible] = result["items"]
    assert visible["title"] == "Public native item"
    assert visible.current_status_id == to_string(activity.id)
  end

  test "string and atom stale aliases are all removed from source-only records" do
    item = %{
      "status_id" => "b",
      "current_status_id" => "c",
      "revision_status_id" => "d",
      id: "catalog:standalone",
      title: "Standalone item",
      status_id: "a"
    }

    assert %{items: [result]} = associate(item)
    assert result |> Map.keys() |> Enum.sort() == [:id, :title]
  end

  test "canonical cached object references can be revalidated" do
    %{item: item, activity: activity} = publication()

    input = %{
      id: "catalog:canonical",
      canonical_object_url: item.activitypub_url,
      title: item.title
    }

    assert %{items: [%{current_status_id: id}]} = associate(input)
    assert id == to_string(activity.id)
  end

  test "a local activity ID still resolves a valid directly addressed revision" do
    reader = insert(:user)
    %{activity: activity} = publication(to: [reader.ap_id])

    assert %{items: [%{revision_status_id: id}]} =
             associate(%{id: to_string(activity.id)}, reader)

    assert id == to_string(activity.id)
    assert %{items: []} = associate(%{id: to_string(activity.id)})
  end

  test "nested native resources receive their existing local post identity" do
    %{item: item, activity: activity} = publication()

    assert %{items: [%{current_status_id: id}]} =
             associate(%{id: "catalog:nested", track: %{url: item.activitypub_url}})

    assert id == to_string(activity.id)
  end

  test "valid text-only posts do not need an attachment" do
    %{item: item, activity: activity} = publication()
    assert %{items: [%{current_status_id: id}]} = associate(item)
    assert id == to_string(activity.id)
  end

  test "standalone catalogue resources do not need social authors" do
    item = %{id: "catalog:book", title: "A book", url: "https://catalog.example/books/one"}
    assert %{items: [^item]} = associate(item)
  end

  @tag :native_discovery_baseline
  test "NUL-bearing identifiers never reach PostgreSQL text parameters" do
    item = %{
      id: "catalog:malformed",
      title: "Usable title",
      url: "https://catalog.example/book/\0"
    }

    assert %{items: [result]} = associate(item)
    assert result == Map.delete(item, :url)
    assert Jason.encode!(result)
  end

  test "invalid UTF-8 lookup identifiers do not discard independently usable metadata" do
    item = %{
      id: "catalog:malformed",
      title: "Usable title",
      url: <<"https://catalog.example/", 255>>
    }

    assert %{items: [result]} = associate(item)
    assert result == Map.delete(item, :url)
    assert Jason.encode!(result)
  end

  test "malformed nested lookup fields retain usable catalogue facts and valid JSON" do
    item = %{id: "catalog:book", title: "A book", book: %{"title" => "Edition", "url" => <<255>>}}
    assert %{items: [result]} = associate(item)
    assert result.book == %{"title" => "Edition"}
    assert Jason.encode!(result)
  end

  test "lookup URLs with credentials are not treated as canonical object identities" do
    %{item: item} = publication()

    uri =
      item.activitypub_url
      |> URI.parse()
      |> Map.put(:userinfo, "user:password")
      |> URI.to_string()

    input = %{id: "catalog:credentials", title: "Metadata", url: uri}
    assert %{items: [^input]} = associate(input)
  end

  test "malformed entries cannot make a mixed discovery page fail" do
    item = %{id: "catalog:book", title: "A book"}
    result = NativeDiscovery.attach_local_status_ids(%{items: [nil, false, 7, "bad", item]})
    assert result.items == [item]
  end

  test "unsupported outer shapes remain unchanged" do
    assert NativeDiscovery.attach_local_status_ids(nil) == nil
    assert NativeDiscovery.attach_local_status_ids(%{items: nil}) == %{items: nil}
    assert NativeDiscovery.attach_local_status_ids(%{}) == %{}
  end

  defp associate(item, reader \\ nil) do
    NativeDiscovery.attach_local_status_ids(%{items: [item]}, reader)
  end

  defp publication(options \\ []) do
    author = Keyword.get_lazy(options, :author, fn -> insert(:user, local: false) end)
    recipients = Keyword.get(options, :to, [@public])
    url = "https://source.example/objects/#{System.unique_integer([:positive])}"

    object =
      insert(:note,
        user: author,
        data: %{
          "id" => url,
          "type" => "Note",
          "actor" => author.ap_id,
          "attributedTo" => author.ap_id,
          "content" => "Public native item",
          "to" => recipients,
          "cc" => []
        }
      )

    activity =
      insert(:note_activity, user: author, note: object, local: false, recipients: recipients)

    item = %{
      id: "catalog:" <> to_string(activity.id),
      activitypub_url: url,
      title: "Public native item"
    }

    %{item: item, activity: activity, object: object, author: author}
  end
end

# end of native_status_references_test.exs
