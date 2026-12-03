# Project: Unfathomably OAuth read-scope parity
# File: streamer_scope_parity_test.exs
# Purpose: Keep delegated live reads within their REST permissions.
# Responsibilities: Subscription scopes and current private-event authority.
# Does not contact production, bypass signatures or claim remote wire coverage.

defmodule Pleroma.Web.StreamerScopeParityTest do
  use Pleroma.Web.ConnCase, async: false

  import Pleroma.Factory

  alias Pleroma.Chat
  alias Pleroma.Chat.MessageReference
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.MastodonAPI.WebsocketHandler
  alias Pleroma.Web.Streamer

  @moduletag needs_streamer: true, capture_log: true
  @combined ["read:statuses", "read:notifications"]

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :federating], true)
    clear_config([:activitypub, :authorized_fetch_mode], false)
    :ok
  end

  for scope <- ["push", "write", "read:statuses", "read:notifications"] do
    test "#{scope} alone does not consent to the combined user stream" do
      user = insert(:user)
      token = insert(:oauth_token, user: user, scopes: [unquote(scope)])
      assert {:error, :unauthorized} = Streamer.get_topic("user", user, token)
    end
  end

  for scopes <- [["read"], ["read:statuses", "read:notifications"]] do
    test "#{inspect(scopes)} grants the combined user stream" do
      user = insert(:user)
      token = insert(:oauth_token, user: user, scopes: unquote(scopes))
      assert {:ok, topic} = Streamer.get_topic("user", user, token)
      assert topic == "user:#{user.id}"
    end
  end

  test "chat-only consent opens the chat stream but not status or combined streams" do
    user = insert(:user)
    token = insert(:oauth_token, user: user, scopes: ["read:chats"])
    assert {:ok, topic} = Streamer.get_topic("user:pleroma_chat", user, token)
    assert topic == "user:pleroma_chat:#{user.id}"
    assert {:error, :unauthorized} = Streamer.get_topic("user", user, token)
    assert {:error, :unauthorized} = Streamer.get_topic("direct", user, token)
  end

  test "status-only consent cannot open a chat stream" do
    user = insert(:user)
    token = insert(:oauth_token, user: user, scopes: ["read:statuses"])
    assert {:error, :unauthorized} = Streamer.get_topic("user:pleroma_chat", user, token)
  end

  for family <- [:notification, :chat, :follow] do
    test "#{family} events honor the current token scope after subscription" do
      user = insert(:user)
      event = prepare(unquote(family), user)
      token = insert(:oauth_token, user: user, scopes: ["read"])
      assert {:ok, _} = Streamer.get_topic_and_add_socket("user", user, token)

      scopes = if unquote(family) == :notification, do: ["read:statuses"], else: @combined
      token |> Ecto.Changeset.change(scopes: scopes) |> Repo.update!()
      dispatch(event)
      refute_receive {:text, _}
      refute_receive {:render_with_user, _, _, _, _}
    end

    test "#{family} events reach a client with their narrow read consent" do
      user = insert(:user)
      event = prepare(unquote(family), user)
      token = insert(:oauth_token, user: user, scopes: Enum.uniq(@combined ++ [event.scope]))
      assert {:ok, _} = Streamer.get_topic_and_add_socket("user", user, token)
      dispatch(event)
      assert_receive message, 1_000

      text =
        case message do
          {:text, text} ->
            text

          {:render_with_user, _, _, _, _} ->
            assert {:push, {:text, text}, _} =
                     WebsocketHandler.handle_info(message, %{user: user, oauth_token: token})

            text
        end

      assert Jason.decode!(text)["event"] == event.name
    end
  end

  for invalidation <- [:revoked, :expired] do
    test "#{invalidation} credentials cannot receive a queued private event" do
      user = insert(:user)
      event = prepare(:follow, user)
      token = insert(:oauth_token, user: user, scopes: ["read"])
      assert {:ok, _} = Streamer.get_topic_and_add_socket("user", user, token)

      case unquote(invalidation) do
        :revoked ->
          Repo.delete!(token)

        :expired ->
          token
          |> Ecto.Changeset.change(valid_until: NaiveDateTime.add(NaiveDateTime.utc_now(), -60))
          |> Repo.update!()
      end

      dispatch(event)
      refute_receive {:text, _}
    end
  end

  test "a stale registry entry cannot use another account's token for private delivery" do
    user = insert(:user)
    event = prepare(:follow, user)
    token = insert(:oauth_token, user: insert(:user), scopes: ["read"])
    Streamer.add_socket("user:#{user.id}", token)
    dispatch(event)
    refute_receive {:text, _}
  end

  for scope <- ["push", "write"], suffix <- ["", "?page=true"] do
    test "#{scope} cannot read the owner inbox #{suffix}" do
      user = insert(:user)
      token = insert(:oauth_token, user: user, scopes: [unquote(scope)])

      response =
        build_conn()
        |> put_req_header("authorization", "Bearer " <> token.token)
        |> get("/users/#{user.nickname}/inbox" <> unquote(suffix))

      assert response.status == 401
    end
  end

  test "owner outbox reads are private and limited tokens receive only public material" do
    user = insert(:user)

    assert {:ok, _} =
             CommonAPI.post(user, %{status: "private scope fixture", visibility: "private"})

    assert :ok = Streamer.wait_for_test_streams(self())
    read = insert(:oauth_token, user: user, scopes: ["read"])
    push = insert(:oauth_token, user: user, scopes: ["push"])
    path = "/users/#{user.nickname}/outbox?page=true"

    owner = build_conn() |> put_req_header("authorization", "Bearer " <> read.token) |> get(path)
    assert json_response(owner, 200) |> Jason.encode!() =~ "private scope fixture"
    assert get_resp_header(owner, "cache-control") == ["private, no-store, max-age=0"]

    public = build_conn() |> put_req_header("authorization", "Bearer " <> push.token) |> get(path)
    refute json_response(public, 200) |> Jason.encode!() =~ "private scope fixture"
  end

  defp dispatch(event) do
    Streamer.stream(event.topic, event.item)
    assert :ok = Streamer.wait_for_test_streams(self())
  end

  defp prepare(:follow, user) do
    %{
      topic: "follow_relationship",
      item: %{follower: user, following: insert(:user), state: :follow_accept},
      scope: "read:follows",
      name: "pleroma:follow_relationships_update"
    }
  end

  defp prepare(:notification, user) do
    other = insert(:user)
    assert {:ok, activity} = CommonAPI.post(other, %{status: "hello @#{user.nickname}"})
    notification = insert(:notification, user: user, activity: activity, type: "mention")
    assert :ok = Streamer.wait_for_test_streams(self())
    %{topic: "user", item: notification, scope: "read:notifications", name: "notification"}
  end

  defp prepare(:chat, user) do
    other = insert(:user)
    assert {:ok, activity} = CommonAPI.post_chat_message(other, user, "private chat fixture")
    object = Object.normalize(activity, fetch: false)
    chat = Chat.get(user.id, other.ap_id)
    reference = MessageReference.for_chat_and_object(chat, object)
    reference = %{reference | chat: chat, object: object}
    assert :ok = Streamer.wait_for_test_streams(self())
    %{topic: "user", item: {user, reference}, scope: "read:chats", name: "pleroma:chat_update"}
  end
end

# end of streamer_scope_parity_test.exs
