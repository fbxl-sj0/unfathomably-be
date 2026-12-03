# Unfathomably: decoded storage and preview boundary regressions
# File: decoded_nesting_boundary_test.exs
# Purpose: Exercise bounded storage nesting and safe preview lookup inputs.
# Responsibilities: Exact boundary, typed-value and persisted-card assertions.
# Does not contact peers, publish production content, or widen database columns.

defmodule Pleroma.Web.ActivityPub.DecodedNestingBoundaryTest do
  use Pleroma.DataCase, async: false

  import Mock

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.JSONSafety
  alias Pleroma.Web.RichMedia.Card
  alias Pleroma.Web.RichMedia.CardFields

  setup do
    clear_config([:rich_media, :enabled], true)
    :ok
  end

  defp nested(0, _kind, value), do: value
  defp nested(count, :map, value), do: %{"child" => nested(count - 1, :map, value)}
  defp nested(count, :list, value), do: [nested(count - 1, :list, value)]

  defp nested(count, :mixed, value) when rem(count, 2) == 0,
    do: %{"child" => nested(count - 1, :mixed, value)}

  defp nested(count, :mixed, value), do: [nested(count - 1, :mixed, value)]

  defp url do
    "https://preview.example/storage-#{System.unique_integer([:positive])}"
  end

  test "sixty-four map containers remain valid" do
    assert JSONSafety.storable?(nested(64, :map, "leaf"))
  end

  test "sixty-five map containers are rejected" do
    refute JSONSafety.storable?(nested(65, :map, "leaf"))
  end

  test "sixty-four list containers remain valid" do
    assert JSONSafety.storable?(nested(64, :list, "leaf"))
  end

  test "sixty-five list containers are rejected" do
    refute JSONSafety.storable?(nested(65, :list, "leaf"))
  end

  test "mixed map and list containers share one depth budget" do
    assert JSONSafety.storable?(nested(64, :mixed, "leaf"))
    refute JSONSafety.storable?(nested(65, :mixed, "leaf"))
  end

  test "empty containers consume a nesting level" do
    assert JSONSafety.storable?(nested(63, :map, []))
    refute JSONSafety.storable?(nested(64, :map, []))
  end

  test "wide shallow geographic data does not consume sibling depth" do
    coordinates = Enum.map(1..5_000, fn index -> [index / 10, index / 20] end)
    assert JSONSafety.storable?(%{"coordinates" => coordinates})
  end

  test "typed timestamps remain valid at the container boundary" do
    assert JSONSafety.storable?(nested(63, :map, ~N[2026-10-09 00:00:00.000000]))
  end

  test "typed timestamps cannot bypass the container boundary" do
    refute JSONSafety.storable?(nested(64, :map, ~N[2026-10-09 00:00:00.000000]))
  end

  test "direct improper lists are rejected without Enumerable failures" do
    refute JSONSafety.storable?(["leaf" | "tail"])
  end

  test "nested improper lists return a deterministic container error" do
    value = %{"items" => ["leaf" | "tail"]}

    assert JSONSafety.validate_field(:data, value) ==
             [data: "contains an invalid PostgreSQL data container"]
  end

  test "depth failures have their own changeset diagnostic" do
    assert JSONSafety.validate_field(:data, nested(65, :map, "leaf")) ==
             [data: "exceeds the PostgreSQL data nesting limit"]
  end

  test "unsafe text retains the existing changeset diagnostic" do
    assert JSONSafety.validate_field(:data, %{"value" => <<0>>}) ==
             [data: "contains invalid PostgreSQL text"]
  end

  test "depth checks do not rewrite signed documents" do
    document = %{
      "id" => url(),
      "signature" => %{"signatureValue" => "proof"},
      "metadata" => nested(64, :map, "leaf")
    }

    original = :erlang.term_to_binary(document)
    refute JSONSafety.storable?(document)
    assert :erlang.term_to_binary(document) == original
  end

  test "object insertion rejects excessive nesting before database publication" do
    id = url()
    data = %{"id" => id, "type" => "Note", "content" => nested(64, :map, "leaf")}
    assert {:error, %Ecto.Changeset{valid?: false}} = Object.create(data)
    refute Object.get_by_ap_id(id)
  end

  test "object changesets diagnose nested storage instead of relying on SQL errors" do
    changeset =
      Object.change(%Object{}, %{data: %{"id" => url(), "metadata" => nested(64, :list, "leaf")}})

    refute changeset.valid?
    assert {"exceeds the PostgreSQL data nesting limit", _} = changeset.errors[:data]
  end

  test "activity changesets reject excessive nesting" do
    changeset =
      Activity.change(%Activity{}, %{
        data: %{"id" => url(), "metadata" => nested(64, :map, "leaf")}
      })

    refute changeset.valid?
    assert {"exceeds the PostgreSQL data nesting limit", _} = changeset.errors[:data]
  end

  test "preview metadata accepts the last supported nesting level" do
    fields = %{"url" => url(), "metadata" => nested(63, :map, "leaf")}
    assert {:ok, ^fields} = CardFields.normalize(fields)
  end

  test "preview metadata rejects the first unsupported nesting level" do
    assert {:error, :invalid_metadata} =
             CardFields.normalize(%{"url" => url(), "metadata" => nested(64, :map, "leaf")})
  end

  test "unsigned display text still permits its declared NUL cleanup" do
    fields = %{"url" => url(), "title" => "a" <> <<0>> <> "b"}
    assert {:ok, normalized} = CardFields.normalize(fields)
    assert normalized["title"] == "ab"
    assert normalized["url"] == fields["url"]
  end

  test "preview identity strings are rejected rather than cleaned" do
    assert {:error, :invalid_metadata} = CardFields.normalize(%{"url" => url() <> <<0>>})
  end

  test "typed preview metadata is rejected without dispatching Enumerable" do
    assert {:error, :invalid_metadata} =
             CardFields.normalize(%{"url" => url(), "metadata" => ~N[2026-10-09 00:00:00.000000]})
  end

  test "a typed preview root is rejected without raising" do
    assert {:error, :invalid_metadata} = CardFields.normalize(%URI{})
  end

  test "improper preview lists are rejected without encoder dispatch" do
    assert {:error, :invalid_metadata} =
             CardFields.normalize(%{"url" => url(), "items" => ["leaf" | "tail"]})
  end

  test "direct card changesets reject typed metadata" do
    changeset =
      Card.changeset(%Card{}, %{
        url_hash: Card.url_to_hash(url()),
        fields: %{"metadata" => %URI{}}
      })

    refute changeset.valid?
  end

  test "a rejected deep update retains the committed good preview" do
    source = url()
    assert {:ok, card} = Card.create(source, %{"title" => "retained"})

    assert {:error, :invalid_metadata} =
             Card.create(source, %{"title" => "rejected", "metadata" => nested(64, :map, "leaf")})

    assert Repo.get!(Card, card.id).fields == card.fields
  end

  test "typed metadata cannot replace a stored good preview" do
    source = url()
    assert {:ok, card} = Card.create(source, %{"title" => "retained"})
    assert {:error, :invalid_metadata} = Card.create(source, %{"metadata" => %URI{}})
    assert Repo.get!(Card, card.id).fields == card.fields
  end

  test "preview reads reject unsafe text before host parsing" do
    with_mock Pleroma.Instances, [:passthrough],
      host: fn _value -> flunk("unsafe host parsing") end do
      assert Card.get_by_url(url() <> <<0>>) == :error
      assert Card.get_by_url(<<255>>) == :error
    end
  end

  test "nonstring preview lookups return the existing unavailable sentinel" do
    assert Card.get_by_url(%{"url" => url()}) == :error
    assert Card.get_by_url(nil) == nil
  end

  test "unsafe backfill inputs do not enqueue JSONB job arguments" do
    with_mock Pleroma.Instances, [:passthrough],
      host: fn _value -> flunk("unsafe host parsing") end do
      assert Card.get_or_backfill_by_url(url() <> <<0>>) == nil
      assert Card.get_or_backfill_by_url(<<255>>) == nil
      assert Card.get_or_backfill_by_url(%{}) == nil
    end
  end

  test "invalid preview deletion is an idempotent no-op" do
    assert Card.delete(nil) == :ok
    assert Card.delete(%{}) == :ok
    assert Card.delete(<<255>>) == :ok
    assert Card.delete(url() <> <<0>>) == :ok
  end

  test "valid long preview URLs remain intact in hash-keyed storage" do
    source = url() <> String.duplicate("x", 4_096)
    assert {:ok, card} = Card.create(source, %{"title" => "retained"})
    assert card.fields["url"] == source
    assert %Card{id: id} = Card.get_by_url(source)
    assert id == card.id
  end
end

# end of decoded_nesting_boundary_test.exs
