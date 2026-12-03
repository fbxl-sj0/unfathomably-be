# Unfathomably BE: atproto/publication_visibility_test.exs
# Exercise real linked sessions and repository requests across visibility changes.
# Owns rollback-only SQL and mocked PDS responses, not external publication.

defmodule Pleroma.ATProto.PublicationVisibilityTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory
  import Tesla.Mock, only: [mock: 1, json: 1]

  alias Pleroma.Activity
  alias Pleroma.ATProto.Crypto
  alias Pleroma.ATProto.Link
  alias Pleroma.ATProto.Publisher
  alias Pleroma.ATProto.Record
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Utils

  @did "did:plc:abcdefghijklmnopqrstuvwx"
  @pds "https://pds.example.org"
  @collection "app.bsky.feed.post"
  @public "https://www.w3.org/ns/activitystreams#Public"

  for mode <- [:private, :local_only, :direct] do
    @mode mode
    @tag :publication_visibility
    test "withdraws an exported Event after its current object becomes #{mode}" do
      {user, record, object} = fixture()

      patch =
        case @mode do
          :private -> %{"to" => [user.ap_id], "cc" => []}
          :local_only -> %{"localOnly" => true}
          :direct -> %{"directMessage" => true}
        end

      object =
        update_object(
          object,
          Map.merge(patch, %{
            "content" => "<p>Private change after publication.</p>",
            "location" => %{"name" => "Hidden venue"}
          })
        )

      capture_pds(record)
      Publisher.publish(update_activity(user, object))
      assert_received {:pds_request, "#{@pds}/xrpc/com.atproto.repo.deleteRecord", body}
      assert body["repo"] == @did
      assert body["collection"] == @collection
      assert body["rkey"] == record.rkey
      refute Map.has_key?(body, "record")
      refute_received {:pds_request, "#{@pds}/xrpc/com.atproto.repo.putRecord", _body}
      assert Repo.get(Record, record.uri) == nil
    end
  end

  test "an inactive owner can still withdraw a now-private record" do
    {user, record, object} = fixture()
    user |> Ecto.Changeset.change(is_active: false) |> Repo.update!()
    User.set_cache(user)
    object = update_object(object, %{"to" => [user.ap_id], "cc" => []})
    capture_pds(record)
    Publisher.publish(update_activity(user, object))
    assert_received {:pds_request, "#{@pds}/xrpc/com.atproto.repo.deleteRecord", _body}
    assert Repo.get(Record, record.uri) == nil
  end

  test "an inactive owner cannot publish a late public update" do
    {user, record, object} = fixture()
    user |> Ecto.Changeset.change(is_active: false) |> Repo.update!()
    User.set_cache(user)
    capture_pds(record)
    Publisher.publish(update_activity(user, object))
    refute_received {:pds_request, _url, _body}
    assert Repo.get!(Record, record.uri).cid == record.cid
  end

  test "export eligibility rejects direct and deleted object grants" do
    data = %{"type" => "Event", "to" => [@public], "cc" => []}
    assert Publisher.exportable_post?(data)
    refute Publisher.exportable_post?(Map.put(data, "directMessage", true))
    refute Publisher.exportable_post?(Map.put(data, "type", "Tombstone"))
  end

  test "keeps a public Event update as a native repository edit with meaningful text" do
    {user, record, object} = fixture()
    object = update_object(object, %{"content" => "<p>Updated description.</p>"})
    capture_pds(record)
    Publisher.publish(update_activity(user, object))
    assert_received {:pds_request, "#{@pds}/xrpc/com.atproto.repo.putRecord", body}
    assert body["record"]["text"] =~ "Community meeting"
    assert body["record"]["text"] =~ "Community hall"
    assert body["record"]["text"] =~ "Updated description."
    refute_received {:pds_request, "#{@pds}/xrpc/com.atproto.repo.deleteRecord", _body}
    assert Repo.get!(Record, record.uri).cid == cid("updated")
  end

  defp fixture do
    user = insert(:user)
    {:ok, access} = Crypto.encrypt("fixture-access-token")
    {:ok, refresh} = Crypto.encrypt("fixture-refresh-token")

    %Link{}
    |> Link.changeset(%{
      user_id: user.id,
      did: @did,
      handle: "reader.example.org",
      pds_url: @pds,
      access_token_ciphertext: access,
      refresh_token_ciphertext: refresh,
      managed: false,
      session_updated_at: DateTime.utc_now()
    })
    |> Repo.insert!()

    object =
      Repo.insert!(%Object{
        data: %{
          "id" => Utils.generate_object_id(),
          "type" => "Event",
          "actor" => user.ap_id,
          "attributedTo" => user.ap_id,
          "name" => "Community meeting",
          "startTime" => "2026-10-15T18:00:00Z",
          "location" => %{"name" => "Community hall"},
          "content" => "<p>Original description.</p>",
          "to" => [@public],
          "cc" => [],
          "published" => DateTime.to_iso8601(DateTime.utc_now())
        }
      })

    rkey = Base.url_encode64(:crypto.strong_rand_bytes(12), padding: false)

    record =
      %Record{}
      |> Record.changeset(%{
        uri: "at://#{@did}/#{@collection}/#{rkey}",
        cid: cid("initial"),
        author_did: @did,
        collection: @collection,
        rkey: rkey,
        data: %{"record" => %{"text" => "Original description."}},
        source: "local",
        local: true,
        ap_object_id: object.data["id"],
        indexed_at: DateTime.utc_now()
      })
      |> Repo.insert!()

    {user, record, object}
  end

  defp update_object(object, patch) do
    object =
      object |> Ecto.Changeset.change(data: Map.merge(object.data, patch)) |> Repo.update!()

    Object.set_cache(object)
    object
  end

  defp update_activity(user, object) do
    Repo.insert!(%Activity{
      actor: user.ap_id,
      recipients: [@public],
      local: true,
      data: %{
        "id" => Utils.generate_activity_id(),
        "type" => "Update",
        "actor" => user.ap_id,
        "object" => object.data["id"]
      }
    })
  end

  defp capture_pds(record) do
    owner = self()

    mock(fn env ->
      assert env.method == :post
      send(owner, {:pds_request, env.url, Jason.decode!(env.body)})

      case env.url do
        "#{@pds}/xrpc/com.atproto.repo.putRecord" ->
          json(%{"uri" => record.uri, "cid" => cid("updated")})

        "#{@pds}/xrpc/com.atproto.repo.deleteRecord" ->
          json(%{})

        _ ->
          flunk("Unexpected provider request")
      end
    end)
  end

  defp cid(label) do
    # CIDv1, DAG-CBOR codec and a SHA-256 multihash for a private test value.
    bytes = <<1, 0x71, 0x12, 0x20, :crypto.hash(:sha256, label)::binary>>
    "b" <> Base.encode32(bytes, case: :lower, padding: false)
  end
end

# end of atproto/publication_visibility_test.exs
