# Project: Unfathomably catalogue discovery
# File: catalogue_visibility_committed_test.exs
# Purpose: Exercise SQL/cache boundaries outside sandbox transactions.
# Responsibilities: Committed metadata, stale cache controls and exact cleanup.
# These isolated QA fixtures do not fetch peers or modify production records.

defmodule Pleroma.Web.ActivityPub.CatalogueVisibilityCommittedTest do
  use Pleroma.DataCase, async: false

  import Ecto.Query
  import Pleroma.Factory

  alias Ecto.Adapters.SQL.Sandbox
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.BookCatalogueDiscovery

  defp with_records(operation) do
    Sandbox.unboxed_run(Repo, fn ->
      token = Ecto.UUID.generate()

      {:ok, fixture} =
        Repo.transaction(fn ->
          viewer = insert(:user)

          creator =
            insert(:user,
              local: false,
              ap_id: "https://catalogue.example/users/#{token}",
              nickname: "#{token}@catalogue.example"
            )

          author =
            Repo.insert!(%Object{
              data: %{
                "id" => "https://catalogue.example/authors/#{token}",
                "type" => "Author",
                "name" => "Committed author",
                "actor" => creator.ap_id
              }
            })

          work =
            Repo.insert!(%Object{
              data: %{
                "id" => "https://catalogue.example/books/#{token}",
                "type" => "Work",
                "title" => token,
                "actor" => creator.ap_id,
                "authors" => [author.data["id"]]
              }
            })

          %{viewer: viewer, creator: creator, author: author, work: work, query: token}
        end)

      object_ids = [fixture.author.data["id"], fixture.work.data["id"]]
      user_ids = [fixture.viewer.id, fixture.creator.id]

      try do
        refute Repo.in_transaction?()
        operation.(fixture)
      after
        Enum.each(object_ids, &Cachex.del(:object_cache, "object:#{&1}"))

        Repo.delete_all(
          from(object in Object, where: fragment("?->>'id'", object.data) in ^object_ids)
        )

        Repo.delete_all(from(user in User, where: user.id in ^user_ids))
      end
    end)
  end

  test "never renders cached public author metadata after its committed audience becomes private" do
    with_records(fn fixture ->
      key = "object:#{fixture.author.data["id"]}"
      assert {:ok, true} = Cachex.put(:object_cache, key, fixture.author)
      assert %Object{} = Object.get_cached_by_ap_id(fixture.author.data["id"])

      assert {:ok, %{items: [%{authors: [_]}]}} =
               BookCatalogueDiscovery.search(%{"q" => fixture.query}, fixture.viewer)

      fixture.author
      |> Ecto.Changeset.change(data: Map.put(fixture.author.data, "to", [fixture.viewer.ap_id]))
      |> Repo.update!()

      assert %Object{data: data} = Object.get_cached_by_ap_id(fixture.author.data["id"])
      refute Map.has_key?(data, "to")

      assert {:ok, %{items: [%{authors: []}]}} =
               BookCatalogueDiscovery.search(%{"q" => fixture.query}, fixture.viewer)

      assert {:ok, %Object{data: ^data}} = Cachex.get(:object_cache, key)
    end)
  end

  test "does not expose a newly private work through a warmed object cache" do
    with_records(fn fixture ->
      assert {:ok, true} =
               Cachex.put(:object_cache, "object:#{fixture.work.data["id"]}", fixture.work)

      assert {:ok, %{items: [_]}} =
               BookCatalogueDiscovery.search(%{"q" => fixture.query}, fixture.viewer)

      fixture.work
      |> Ecto.Changeset.change(data: Map.put(fixture.work.data, "to", [fixture.viewer.ap_id]))
      |> Repo.update!()

      assert %Object{data: cached} = Object.get_cached_by_ap_id(fixture.work.data["id"])
      refute Map.has_key?(cached, "to")

      assert {:ok, %{items: []}} =
               BookCatalogueDiscovery.search(%{"q" => fixture.query}, fixture.viewer)
    end)
  end

  test "applies committed domain policy to a stale caller without removing shared metadata" do
    with_records(fn fixture ->
      assert {:ok, %{items: [_]}} =
               BookCatalogueDiscovery.search(%{"q" => fixture.query}, fixture.viewer)

      blocked_viewer =
        fixture.viewer
        |> Ecto.Changeset.change(domain_blocks: ["catalogue.example"])
        |> Repo.update!()

      assert fixture.viewer.domain_blocks == []

      assert {:ok, %{items: []}} =
               BookCatalogueDiscovery.search(%{"q" => fixture.query}, fixture.viewer)

      assert %Object{} = Repo.get(Object, fixture.work.id)
      assert %Object{} = Repo.get(Object, fixture.author.id)
      blocked_viewer |> Ecto.Changeset.change(domain_blocks: []) |> Repo.update!()

      assert {:ok, %{items: [_]}} =
               BookCatalogueDiscovery.search(%{"q" => fixture.query}, fixture.viewer)
    end)
  end
end

# end of catalogue_visibility_committed_test.exs
