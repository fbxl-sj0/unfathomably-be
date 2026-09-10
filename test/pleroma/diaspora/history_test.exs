# Unfathomably BE
# ----------------
#
# File: test/pleroma/diaspora/history_test.exs
#
# Purpose:
#   Exercise signed diaspora* history, reshares, and public fetch boundaries.
#
# Responsibilities:
#   - build independent RSA-signed native fixtures without public social writes
#   - test author, GUID, follow, visibility, and response-size constraints
#   - prove duplicate projection and protocol-compatible local fetching
#
# This file intentionally does NOT contact public pods.

defmodule Pleroma.Diaspora.HistoryTest do
  use Pleroma.DataCase

  import Pleroma.Factory
  import Tesla.Mock

  alias Pleroma.Activity
  alias Pleroma.Diaspora.Bridge
  alias Pleroma.Diaspora.Fetcher
  alias Pleroma.Diaspora.Identities
  alias Pleroma.Diaspora.Protocol
  alias Pleroma.Diaspora.Store
  alias Pleroma.Keys
  alias Pleroma.Object
  alias Pleroma.User
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.Diaspora.FetchController
  alias Pleroma.Web.Diaspora.ReceiveController
  alias Pleroma.Workers.DiasporaHistoryWorker
  alias Plug.Test, as: PlugTest

  @guid "0123456789abcdef0123456789abcdef"
  @root_guid "fedcba9876543210fedcba9876543210"
  @author "alice@diaspora.example"
  @root_author "bob@other.example"

  setup do
    clear_config([Pleroma.Diaspora, :enabled], true)
    clear_config([Pleroma.ATProto, :enabled], false)
    clear_config([Pleroma.Nostr, :enabled], false)

    {remote, keys} = identity(@author, @guid, "https://diaspora.example")
    {root_user, root_keys} = identity(@root_author, @root_guid, "https://other.example")
    follower = insert(:user)
    {:ok, _, _} = User.follow(follower, remote)

    mock(fn _ -> %Tesla.Env{status: 404, body: ""} end)

    %{remote: remote, keys: keys, root_user: root_user, root_keys: root_keys, follower: follower}
  end

  test "history JSON supplies only bounded public GUID candidates", %{remote: remote} do
    items =
      for i <- 1..15 do
        %{
          "guid" => String.pad_leading(to_string(i), 32, "0"),
          "public" => true,
          "author" => %{"diaspora_id" => @author},
          "text" => "Unsigned text must never be imported"
        }
      end

    mock(fn _ -> %Tesla.Env{status: 200, body: Jason.encode!(items)} end)
    assert {:ok, guids} = Fetcher.history(Identities.get_by_user(remote))
    assert length(guids) == 10
    assert hd(guids) == String.pad_leading("10", 32, "0")
    assert Store.get(hd(guids)) == nil
  end

  test "history rejects private, foreign-author and path-injection hints", %{remote: remote} do
    items = [
      %{"guid" => @guid, "public" => false, "author" => %{"diaspora_id" => @author}},
      %{"guid" => @root_guid, "public" => true, "author" => %{"diaspora_id" => @root_author}},
      %{"guid" => "../receive/public", "public" => true, "author" => %{"diaspora_id" => @author}}
    ]

    mock(fn _ -> %Tesla.Env{status: 200, body: Jason.encode!(items)} end)
    assert {:ok, []} = Fetcher.history(Identities.get_by_user(remote))
  end

  test "fetch verifies the expected GUID and author signature", %{keys: keys} do
    envelope = signed(post_xml(@author, @guid), @author, keys)
    mock(fn _ -> %Tesla.Env{status: 200, body: envelope} end)

    assert {:ok, %{"guid" => @guid, "author" => @author}, _xml} =
             Fetcher.fetch_post(@author, @guid)

    assert {:error, :invalid_fetched_post} = Fetcher.fetch_post(@author, @root_guid)
  end

  test "fetch rejects forged content, unsigned JSON and oversized responses", %{keys: keys} do
    xml = post_xml(@author, @guid)
    envelope = signed(xml, @author, keys)
    forged = String.replace(envelope, Base.url_encode64(xml), Base.url_encode64(xml <> " "))
    mock(fn _ -> %Tesla.Env{status: 200, body: forged} end)
    assert {:error, :invalid_envelope} = Fetcher.fetch_post(@author, @guid)

    mock(fn _ -> %Tesla.Env{status: 200, body: Jason.encode!(%{"guid" => @guid})} end)
    assert {:error, :invalid_envelope} = Fetcher.fetch_post(@author, @guid)

    mock(fn _ -> %Tesla.Env{status: 200, body: String.duplicate("x", 2_097_153)} end)
    assert {:error, :invalid_response} = Fetcher.fetch_post(@author, @guid)
  end

  test "private and missing-public status messages never become public", %{keys: keys} do
    for public <- ["false", nil] do
      xml = post_xml(@author, @guid, public)
      envelope = signed(xml, @author, keys)
      mock(fn _ -> %Tesla.Env{status: 200, body: envelope} end)
      assert {:error, :invalid_fetched_post} = Fetcher.fetch_post(@author, @guid)
      assert {:error, :not_relevant} = Bridge.receive_public(envelope)
      assert Store.get(@guid) == nil
    end
  end

  test "followed history imports once and avoids refetching projected posts", %{keys: keys} do
    mock(fn _ ->
      %Tesla.Env{status: 200, body: signed(post_xml(@author, @guid), @author, keys)}
    end)

    assert :ok = Bridge.fetch_followed_post(@author, @guid)
    record = Store.get(@guid)
    activity = Activity.get_by_id(record.ap_activity_id)
    refute activity.local
    object = Object.normalize(activity, fetch: false)
    assert object.data["content"] =~ "Native public post"
    assert object.data["unfathomably:diaspora"]["author"] == @author

    mock(fn _ -> flunk("A projected history entry should not be fetched again") end)
    assert :ok = Bridge.fetch_followed_post(@author, @guid)
    assert Store.get(@guid).ap_activity_id == activity.id
  end

  test "unfollow cancels queued history without requesting a pod", %{
    remote: remote,
    follower: follower
  } do
    {:ok, _, _} = User.unfollow(follower, remote)
    mock(fn _ -> flunk("An unfollowed account must not be fetched") end)

    assert {:cancel, :not_followed} =
             DiasporaHistoryWorker.perform(%Oban.Job{args: %{"user_id" => remote.id}})
  end

  test "repeated profile requests coalesce while unrelated viewers cannot enqueue", %{
    remote: remote,
    follower: follower
  } do
    assert {:ok, first} = DiasporaHistoryWorker.enqueue_for_user(remote, follower)
    assert {:ok, second} = DiasporaHistoryWorker.enqueue_for_user(remote, follower)
    assert first.id == second.id
    assert :ignored = DiasporaHistoryWorker.enqueue_for_user(remote, insert(:user))
  end

  test "a followed reshare fetches its signed original before projecting a remote boost", %{
    keys: keys,
    root_keys: root_keys
  } do
    root = signed(post_xml(@root_author, @root_guid), @root_author, root_keys)

    mock(fn %{url: url} ->
      assert url == "https://other.example/fetch/post/#{@root_guid}"
      %Tesla.Env{status: 200, body: root}
    end)

    envelope = signed(reshare_xml(), @author, keys)
    assert :ok = Bridge.receive_public(envelope)
    original = Store.get(@root_guid)
    reshare = Store.get(@guid)
    refute is_nil(original.ap_activity_id)
    announce = Activity.get_by_id(reshare.ap_activity_id)
    assert announce.data["type"] == "Announce"
    refute announce.local
    assert :ok = Bridge.receive_public(envelope)
    assert Store.get(@guid).ap_activity_id == announce.id
  end

  test "cached reshare roots must belong to the stated original author", %{keys: keys} do
    xml = post_xml(@author, @root_guid)
    {:ok, data} = Protocol.parse_entity(xml)
    assert {:ok, _} = Store.put(data, xml)
    mock(fn _ -> flunk("A conflicting cached author must not be fetched") end)

    assert {:error, :reshare_author_mismatch} =
             Bridge.receive_public(signed(reshare_xml(), @author, keys))

    assert Store.get(@guid) == nil
  end

  test "unrelated reshares do not initiate root fetches", %{root_keys: keys} do
    xml =
      String.replace(
        reshare_xml(),
        "<author>#{@author}</author>",
        "<author>#{@root_author}</author>"
      )

    mock(fn _ -> flunk("An unrelated reshare must not trigger network requests") end)
    assert {:error, :not_relevant} = Bridge.receive_public(signed(xml, @root_author, keys))
  end

  test "a temporary root failure asks the sender to retry instead of returning a permanent 400",
       %{
         keys: keys
       } do
    mock(fn _ -> %Tesla.Env{status: 503, body: "Unavailable"} end)
    envelope = signed(reshare_xml(), @author, keys)
    conn = ReceiveController.public(PlugTest.conn(:post, "/receive/public"), %{"xml" => envelope})
    assert conn.status == 503
    assert Plug.Conn.get_resp_header(conn, "retry-after") == ["60"]
    assert Store.get(@guid) == nil
  end

  test "native GUID collisions cannot reuse another author's projection" do
    xml = post_xml(@author, @guid)
    {:ok, data} = Protocol.parse_entity(xml)
    {:ok, stored} = Store.put(data, xml)
    assert {:error, :guid_conflict} = Store.put(Map.put(data, "author", @root_author), xml)
    assert Store.get(@guid).author == stored.author
  end

  test "standard post fetch serves local public status messages but not private activities" do
    user = insert(:user)
    {:ok, activity} = CommonAPI.post(user, %{status: "Public native fetch fixture"})
    author = Pleroma.Diaspora.diaspora_id(user)
    xml = post_xml(author, @guid)
    {:ok, data} = Protocol.parse_entity(xml)
    {:ok, _} = Store.put(data, xml, local: true, ap_activity_id: activity.id)

    conn =
      FetchController.show(PlugTest.conn(:get, "/fetch/post/#{@guid}"), %{
        "type" => "post",
        "guid" => @guid
      })

    assert conn.status == 200
    assert conn.resp_body =~ "<me:env"

    assert FetchController.show(PlugTest.conn(:get, "/"), %{
             "type" => "comment",
             "guid" => @guid
           }).status == 404

    {:ok, private} = CommonAPI.post(user, %{status: "Private", visibility: "private"})
    {:ok, private_data} = Protocol.parse_entity(post_xml(author, @root_guid))
    {:ok, _} = Store.put(private_data, xml, local: true, ap_activity_id: private.id)

    assert FetchController.show(PlugTest.conn(:get, "/"), %{
             "type" => "post",
             "guid" => @root_guid
           }).status == 404
  end

  defp identity(author, guid, pod) do
    {:ok, keys} = Keys.generate_rsa_pem()
    {:ok, _private, public} = Keys.keys_from_pem(keys)
    pem = :public_key.pem_encode([:public_key.pem_entry_encode(:RSAPublicKey, public)])

    {:ok, user} =
      Identities.upsert(%{
        diaspora_id: author,
        guid: guid,
        pod_url: pod,
        profile_url: pod <> "/people/" <> guid,
        receive_url: pod <> "/receive/users/" <> guid,
        public_key: pem,
        name: "Native fixture",
        nickname: "native",
        avatar_url: nil
      })

    {user, keys}
  end

  defp post_xml(author, guid, public \\ "true") do
    visibility = if public, do: "<public>#{public}</public>", else: ""

    "<status_message><author>#{author}</author><guid>#{guid}</guid>" <>
      "<created_at>2026-09-09T10:00:00Z</created_at>#{visibility}" <>
      "<text>Native public post</text></status_message>"
  end

  defp reshare_xml do
    "<reshare><author>#{@author}</author><guid>#{@guid}</guid>" <>
      "<created_at>2026-09-09T10:00:00Z</created_at>" <>
      "<root_author>#{@root_author}</root_author><root_guid>#{@root_guid}</root_guid></reshare>"
  end

  defp signed(xml, author, keys) do
    {:ok, private, _public} = Keys.keys_from_pem(keys)
    data = Base.url_encode64(xml)

    input =
      Enum.join(
        [
          data,
          Base.url_encode64("application/xml"),
          Base.url_encode64("base64url"),
          Base.url_encode64("RSA-SHA256")
        ],
        "."
      )

    signature = Base.url_encode64(:public_key.sign(input, :sha256, private))

    "<me:env xmlns:me=\"http://salmon-protocol.org/ns/magic-env\">" <>
      "<me:data type=\"application/xml\">#{data}</me:data><me:encoding>base64url</me:encoding>" <>
      "<me:alg>RSA-SHA256</me:alg><me:sig key_id=\"#{Base.url_encode64(author)}\">" <>
      "#{signature}</me:sig></me:env>"
  end
end

# end of test/pleroma/diaspora/history_test.exs
