# Unfathomably BE: book_catalogue_discovery_test.exs
# Verify bounded local discovery and private-reference protection, not remote IO.

defmodule Pleroma.Web.ActivityPub.BookCatalogueDiscoveryTest do
  use Pleroma.DataCase, async: true

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.FollowingRelationship
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.RepositoryQueryProbe
  alias Pleroma.User
  alias Pleroma.UserRelationship
  alias Pleroma.Web.ActivityPub.BookCatalogueDiscovery

  @public "https://www.w3.org/ns/activitystreams#Public"

  defp book(title, extra \\ %{}) do
    Repo.insert!(%Object{
      data:
        Map.merge(
          %{
            "id" => "https://books.example/book/#{Ecto.UUID.generate()}",
            "type" => "Work",
            "title" => title
          },
          extra
        )
    })
  end

  test "returns genuinely unaddressed and explicitly public books, not private audiences" do
    user = insert(:user)
    first = book("Unaddressed")
    second = book("Public", %{"to" => [@public]})
    book("Private", %{"to" => [user.ap_id]})
    book("Blind private", %{"bto" => [user.ap_id]})
    book("Malformed", %{"audience" => %{}})
    {:ok, result} = BookCatalogueDiscovery.search(%{}, user)

    assert MapSet.new(Enum.map(result.items, & &1.id)) ==
             MapSet.new([first.data["id"], second.data["id"]])
  end

  test "lists editions by exact work identity, including embedded references" do
    user = insert(:user)
    work = book("Same title")
    other = book("Same title")
    first = book("Paperback", %{"type" => "Edition", "work" => work.data["id"]})
    second = book("Hardcover", %{"type" => "Edition", "work" => %{"id" => work.data["id"]}})
    book("Wrong work", %{"type" => "Edition", "work" => other.data["id"]})

    book("Private edition", %{
      "type" => "Edition",
      "work" => work.data["id"],
      "to" => [user.ap_id]
    })

    assert {:ok, result} =
             BookCatalogueDiscovery.search(
               %{"kind" => "edition", "work" => work.data["id"]},
               user
             )

    assert MapSet.new(result.items, & &1.id) == MapSet.new([first.data["id"], second.data["id"]])
  end

  test "refuses unknown, private, blocked and malformed parent selectors" do
    user = insert(:user)
    creator = insert(:user)
    private = book("Private work", %{"to" => [user.ap_id]})
    blocked = book("Blocked work", %{"actor" => creator.ap_id})

    Repo.insert!(%UserRelationship{
      source_id: user.id,
      target_id: creator.id,
      relationship_type: :block
    })

    for value <- [
          private.data["id"],
          blocked.data["id"],
          "https://unknown.example/work",
          "file:///etc/passwd",
          %{},
          String.duplicate("x", 2049)
        ] do
      assert {:error, _} =
               BookCatalogueDiscovery.search(%{"kind" => "edition", "work" => value}, user)
    end

    assert {:error, _} =
             BookCatalogueDiscovery.search(
               %{"kind" => "work", "work" => blocked.data["id"]},
               user
             )
  end

  test "paginates editions without crossing into a different work" do
    user = insert(:user)
    work = book("Parent")
    Enum.each(1..19, &book("Edition #{&1}", %{"type" => "Edition", "work" => work.data["id"]}))
    filters = %{"kind" => "edition", "work" => work.data["id"]}
    assert {:ok, first} = BookCatalogueDiscovery.search(filters, user)
    assert length(first.items) == 16

    assert {:ok, second} =
             BookCatalogueDiscovery.search(Map.put(filters, "before", first.next_before), user)

    assert length(second.items) == 3
    refute second.has_more
    assert MapSet.disjoint?(MapSet.new(first.items, & &1.id), MapSet.new(second.items, & &1.id))
  end

  test "paginates without repeating records or counting the table" do
    user = insert(:user)
    Enum.each(1..19, &book("Page #{&1}"))
    {:ok, first} = BookCatalogueDiscovery.search(%{}, user)
    assert length(first.items) == 16
    assert first.has_more
    {:ok, second} = BookCatalogueDiscovery.search(%{"before" => first.next_before}, user)
    assert length(second.items) == 3
    refute second.has_more

    assert MapSet.disjoint?(
             MapSet.new(Enum.map(first.items, & &1.id)),
             MapSet.new(Enum.map(second.items, & &1.id))
           )
  end

  test "treats SQL wildcard characters as literal title text" do
    user = insert(:user)
    exact = book("100%_Correct")
    book("100xxCorrect")
    {:ok, result} = BookCatalogueDiscovery.search(%{"q" => "%_"}, user)
    assert Enum.map(result.items, & &1.id) == [exact.data["id"]]
  end

  test "selects authors and editions by their actual object type" do
    user = insert(:user)
    author = book("Author", %{"type" => "Author"})
    edition = book("Edition", %{"type" => "Edition"})
    book("Wrong type")
    {:ok, authors} = BookCatalogueDiscovery.search(%{"kind" => "author"}, user)
    {:ok, editions} = BookCatalogueDiscovery.search(%{"kind" => "edition"}, user)
    assert Enum.map(authors.items, & &1.id) == [author.data["id"]]
    assert Enum.map(editions.items, & &1.id) == [edition.data["id"]]
  end

  test "does not fetch unknown authors or expose cached private author metadata" do
    user = insert(:user)
    private = book("Private biography", %{"type" => "Author", "to" => [user.ap_id]})
    book("A book", %{"authors" => [private.data["id"], "https://unknown.example/author/1"]})
    {:ok, result} = BookCatalogueDiscovery.search(%{}, user)
    assert [%{authors: [], fields: %{author_uri: nil}}] = result.items
  end

  test "does not claim remote metadata is editable or owned" do
    user = insert(:user)
    book("Remote book")
    {:ok, result} = BookCatalogueDiscovery.search(%{}, user)
    assert [%{can_edit: false, activity_id: nil}] = result.items
    {:ok, owned} = BookCatalogueDiscovery.search(%{"owned" => "1"}, user)
    assert owned.items == []
  end

  test "shows a cached visible last editor but not a blocked editor" do
    viewer = insert(:user)
    creator = insert(:user)

    editor =
      insert(:user,
        local: false,
        ap_id: "https://editor.example/actors/catalogue-editor",
        nickname: "editor@editor.example",
        name: "Catalogue Editor"
      )

    book = book("Edited book", %{"actor" => creator.ap_id, "lastEditedBy" => editor.ap_id})

    assert {:ok, %{items: [visible]}} = BookCatalogueDiscovery.search(%{}, viewer)
    assert visible.id == book.data["id"]
    assert visible.last_edited_by == %{id: editor.ap_id, title: "Catalogue Editor"}

    Repo.insert!(%UserRelationship{
      source_id: viewer.id,
      target_id: editor.id,
      relationship_type: :block
    })

    assert {:ok, %{items: [still_visible]}} = BookCatalogueDiscovery.search(%{}, viewer)
    assert still_visible.id == book.data["id"]
    assert still_visible.last_edited_by == nil
  end

  test "removes non-content markup from remote catalogue descriptions" do
    user = insert(:user)

    object =
      book("Description with markup", %{
        "description" =>
          "<p>A useful summary</p><script>tracking()</script><style>.hidden { display: none }</style>"
      })

    assert {:ok, %{items: [item]}} = BookCatalogueDiscovery.search(%{}, user)
    assert item.id == object.data["id"]
    assert item.description =~ "A useful summary"
    refute item.description =~ "tracking()"
    refute item.description =~ "display: none"
  end

  test "rejects malformed filters before querying" do
    user = insert(:user)

    for filters <- [
          %{"kind" => "review"},
          %{"q" => %{}},
          %{"q" => <<0>>},
          %{"q" => <<255>>},
          %{"q" => String.duplicate("x", 201)},
          %{"owned" => "true"},
          %{"before" => "undefined"},
          %{"before" => "-1"},
          %{"before" => "9223372036854775808"}
        ] do
      assert {:error, _} = BookCatalogueDiscovery.search(filters, user)
    end

    assert {:error, _} = BookCatalogueDiscovery.search(%{}, nil)
  end

  test "accepts null audiences but never crashes on malformed remote prose" do
    user = insert(:user)

    object =
      book("Malformed prose", %{"to" => nil, "source" => "not a source map", "description" => %{}})

    {:ok, result} = BookCatalogueDiscovery.search(%{}, user)
    assert [%{id: id, description: ""}] = result.items
    assert id == object.data["id"]
  end

  test "ownership uses the shared object identity for URI and embedded Create objects" do
    user = insert(:user)

    Enum.each([:uri, :embedded], fn shape ->
      object = book("Owned #{shape}")
      target = if shape == :uri, do: object.data["id"], else: %{"id" => object.data["id"]}

      Repo.insert!(%Activity{
        actor: user.ap_id,
        local: true,
        recipients: [@public],
        data: %{
          "id" => "https://books.example/activities/#{Ecto.UUID.generate()}",
          "type" => "Create",
          "actor" => user.ap_id,
          "object" => target
        }
      })
    end)

    {:ok, result} = BookCatalogueDiscovery.search(%{"owned" => "1"}, user)
    assert length(result.items) == 2
  end

  test "uses configured media proxying and rejects unsafe cover references" do
    user = insert(:user)
    safe = book("Safe cover", %{"cover" => %{"url" => "https://books.example/cover.png"}})
    unsafe = book("Unsafe cover", %{"cover" => %{"url" => "file:///etc/passwd"}})
    {:ok, result} = BookCatalogueDiscovery.search(%{}, user)

    assert Enum.find(result.items, &(&1.id == safe.data["id"])).cover_url ==
             Pleroma.Web.MediaProxy.url("https://books.example/cover.png")

    assert Enum.find(result.items, &(&1.id == unsafe.data["id"])).cover_url == nil
  end

  test "hides a blocked creator independently for each reader" do
    viewer = insert(:user)
    other = insert(:user)
    creator = insert(:user)
    book("Blocked creator", %{"actor" => creator.ap_id})

    Repo.insert!(%UserRelationship{
      source_id: viewer.id,
      target_id: creator.id,
      relationship_type: :block
    })

    assert {:ok, %{items: []}} = BookCatalogueDiscovery.search(%{}, viewer)
    assert {:ok, %{items: [_]}} = BookCatalogueDiscovery.search(%{}, other)
  end

  test "rechecks block expiry without warming another reader policy" do
    viewer = insert(:user)
    creator = insert(:user)
    book("Expired exclusion", %{"actor" => creator.ap_id})

    edge =
      Repo.insert!(%UserRelationship{
        source_id: viewer.id,
        target_id: creator.id,
        relationship_type: :block,
        expires_at: DateTime.add(DateTime.truncate(DateTime.utc_now(), :second), 3600, :second)
      })

    assert {:ok, %{items: []}} = BookCatalogueDiscovery.search(%{}, viewer)

    edge
    |> Ecto.Changeset.change(
      expires_at: DateTime.add(DateTime.truncate(DateTime.utc_now(), :second), -60, :second)
    )
    |> Repo.update!()

    assert {:ok, %{items: [_]}} = BookCatalogueDiscovery.search(%{}, viewer)
  end

  test "reads current domain blocks even when the caller user struct is stale" do
    viewer = insert(:user)
    book("Origin exclusion")
    assert {:ok, %{items: [_]}} = BookCatalogueDiscovery.search(%{}, viewer)
    viewer |> Ecto.Changeset.change(domain_blocks: ["books.example"]) |> Repo.update!()
    assert {:ok, %{items: []}} = BookCatalogueDiscovery.search(%{}, viewer)
  end

  test "preserves accepted follow exceptions but not pending requests or actor blocks" do
    viewer = insert(:user, domain_blocks: ["catalogue.example"])

    creator =
      insert(:user,
        local: false,
        ap_id: "https://catalogue.example/creator",
        nickname: "creator@catalogue.example"
      )

    book("Followed catalogue", %{"actor" => creator.ap_id})

    follow =
      Repo.insert!(%FollowingRelationship{
        follower_id: viewer.id,
        following_id: creator.id,
        state: :follow_pending
      })

    assert {:ok, %{items: []}} = BookCatalogueDiscovery.search(%{}, viewer)
    follow |> Ecto.Changeset.change(state: :follow_accept) |> Repo.update!()
    assert {:ok, %{items: [_]}} = BookCatalogueDiscovery.search(%{}, viewer)

    Repo.insert!(%UserRelationship{
      source_id: viewer.id,
      target_id: creator.id,
      relationship_type: :block
    })

    assert {:ok, %{items: []}} = BookCatalogueDiscovery.search(%{}, viewer)
  end

  test "uses the current verified handle domain as well as the creator host" do
    viewer = insert(:user, domain_blocks: ["handles.example"])

    creator =
      insert(:user,
        local: false,
        ap_id: "https://hosting.example/creator",
        nickname: "creator@handles.example"
      )

    book("Handle exclusion", %{"attributedTo" => %{"id" => creator.ap_id}})
    assert {:ok, %{items: []}} = BookCatalogueDiscovery.search(%{}, viewer)
    creator |> Ecto.Changeset.change(nickname: "creator@allowed.example") |> Repo.update!()
    assert {:ok, %{items: [_]}} = BookCatalogueDiscovery.search(%{}, viewer)
  end

  test "filters blocked authors and work references without hiding an unrelated edition" do
    viewer = insert(:user)
    creator = insert(:user)
    author = book("Hidden biography", %{"type" => "Author", "actor" => creator.ap_id})
    work = book("Hidden work", %{"actor" => creator.ap_id})

    book("Visible edition", %{
      "type" => "Edition",
      "authors" => [author.data["id"]],
      "work" => work.data["id"]
    })

    Repo.insert!(%UserRelationship{
      source_id: viewer.id,
      target_id: creator.id,
      relationship_type: :block
    })

    assert {:ok, %{items: [%{authors: [], work: nil, fields: %{author_uri: nil, work: nil}}]}} =
             BookCatalogueDiscovery.search(%{"kind" => "edition"}, viewer)
  end

  test "preserves requested reference order and types while leaving unknown items pending" do
    viewer = insert(:user)
    first = book("First author", %{"type" => "Author"})
    second = book("Second author", %{"type" => "Author"})
    wrong = book("Not an author", %{"type" => "Edition"})

    book("Ordered references", %{
      "authors" => [
        second.data["id"],
        "https://unknown.example/author",
        wrong.data["id"],
        first.data["id"],
        second.data["id"]
      ]
    })

    assert {:ok, %{items: [%{authors: authors}]}} = BookCatalogueDiscovery.search(%{}, viewer)
    assert Enum.map(authors, & &1.id) == [second.data["id"], first.data["id"], second.data["id"]]
  end

  test "advances an empty excluded window without losing an older visible book" do
    viewer = insert(:user)
    creator = insert(:user)
    allowed = book("Older visible book")
    Enum.each(1..65, &book("Excluded #{&1}", %{"actor" => creator.ap_id}))

    Repo.insert!(%UserRelationship{
      source_id: viewer.id,
      target_id: creator.id,
      relationship_type: :block
    })

    assert {:ok, %{items: [], has_more: true, next_before: cursor}} =
             BookCatalogueDiscovery.search(%{}, viewer)

    assert is_binary(cursor)

    assert {:ok, %{items: [%{id: id}], has_more: false, next_before: nil}} =
             BookCatalogueDiscovery.search(%{"before" => cursor}, viewer)

    assert id == allowed.data["id"]
  end

  test "does not repeat visible records when exclusions divide the page" do
    viewer = insert(:user)
    creator = insert(:user)

    Enum.each(1..38, fn index ->
      book(
        "Interleaved #{index}",
        if(rem(index, 2) == 0, do: %{"actor" => creator.ap_id}, else: %{})
      )
    end)

    Repo.insert!(%UserRelationship{
      source_id: viewer.id,
      target_id: creator.id,
      relationship_type: :block
    })

    assert {:ok, first} = BookCatalogueDiscovery.search(%{}, viewer)
    assert length(first.items) == 16
    assert {:ok, second} = BookCatalogueDiscovery.search(%{"before" => first.next_before}, viewer)
    assert length(second.items) == 3
    refute second.has_more
    assert MapSet.disjoint?(MapSet.new(first.items, & &1.id), MapSet.new(second.items, & &1.id))
  end

  test "keeps actual SQL query cost constant across a full page of referenced works" do
    viewer = insert(:user)
    creator = insert(:user)
    author = book("Shared author", %{"type" => "Author", "actor" => creator.ap_id})

    Enum.each(1..16, fn index ->
      book("Budget item #{index}", %{"actor" => creator.ap_id, "authors" => [author.data["id"]]})
    end)

    {{:ok, one}, one_queries} =
      RepositoryQueryProbe.capture(fn ->
        BookCatalogueDiscovery.search(%{"q" => "Budget item 16"}, viewer)
      end)

    {{:ok, page}, page_queries} =
      RepositoryQueryProbe.capture(fn ->
        BookCatalogueDiscovery.search(%{"q" => "Budget item"}, viewer)
      end)

    assert length(one.items) == 1
    assert length(page.items) == 16
    assert length(one_queries) == length(page_queries)
    assert length(page_queries) <= 7
    assert Enum.count(page_queries, &String.contains?(&1.query, ~s(FROM "objects"))) == 2
    assert Enum.count(page_queries, &String.contains?(&1.query, ~s(FROM "activities"))) == 1
  end

  test "rejects missing and inactive viewer rows rather than trusting stale authentication data" do
    viewer = insert(:user)
    book("Viewer state")
    viewer |> Ecto.Changeset.change(is_active: false) |> Repo.update!()
    assert {:error, _} = BookCatalogueDiscovery.search(%{}, viewer)
    assert {:error, _} = BookCatalogueDiscovery.search(%{}, %User{id: nil})
    Repo.delete!(viewer)
    assert {:error, _} = BookCatalogueDiscovery.search(%{}, viewer)
  end
end

# end of book_catalogue_discovery_test.exs
