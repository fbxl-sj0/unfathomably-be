# Unfathomably streaming transport
# File: websocket_subscription_lifetime_test.exs
# Purpose: Exercise bounded topic ownership, timer cleanup and log redaction.
# Streamer registration is mocked; this does not prove wire delivery or HA fanout.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.MastodonAPI.WebsocketSubscriptionLifetimeTest do
  use Pleroma.DataCase

  import ExUnit.CaptureLog
  import Mock

  alias Pleroma.Web.MastodonAPI.WebsocketHandler
  alias Pleroma.Web.OAuth.Token
  alias Pleroma.Web.Streamer

  defp state(topics \\ []) do
    %{user: nil, oauth_token: nil, topics: topics, count: 0, timer: nil}
  end

  defp event(params, state) do
    WebsocketHandler.handle_in({Jason.encode!(params), [opcode: :text]}, state)
  end

  defp topic_mock(stream, _user, _token, _params), do: {:ok, "stream:" <> stream}

  test "accepts 32 unique topics but refuses a 33rd without registration" do
    with_mock Streamer,
      get_topic: &topic_mock/4,
      add_socket: fn _topic, _token -> :ok end do
      full =
        Enum.reduce(1..32, state(), fn index, current ->
          assert {:reply, :ok, {:text, _message}, updated} =
                   event(%{"type" => "subscribe", "stream" => "topic#{index}"}, current)

          updated
        end)

      assert length(full.topics) == 32

      assert {:reply, :error, {:text, message}, ^full} =
               event(%{"type" => "subscribe", "stream" => "overflow"}, full)

      assert message =~ "too_many_subscriptions"
      refute called(Streamer.add_socket("stream:overflow", nil))
    end
  end

  test "a duplicate remains ignored at capacity" do
    topics = Enum.map(1..32, &"stream:topic#{&1}")

    with_mock Streamer,
      get_topic: &topic_mock/4,
      add_socket: fn _topic, _token -> :ok end do
      full = state(topics)

      assert {:reply, :error, {:text, message}, ^full} =
               event(%{"type" => "subscribe", "stream" => "topic1"}, full)

      assert message =~ "ignored"
      refute called(Streamer.add_socket("stream:topic1", nil))
    end
  end

  test "unsubscribe frees capacity for a replacement topic" do
    with_mock Streamer,
      get_topic: &topic_mock/4,
      add_socket: fn _topic, _token -> :ok end,
      remove_socket: fn _topic -> :ok end do
      full = state(Enum.map(1..32, &"stream:topic#{&1}"))

      assert {:reply, :ok, {:text, _message}, available} =
               event(%{"type" => "unsubscribe", "stream" => "topic1"}, full)

      assert length(available.topics) == 31

      assert {:reply, :ok, {:text, _message}, replacement} =
               event(%{"type" => "subscribe", "stream" => "replacement"}, available)

      assert length(replacement.topics) == 32
      assert_called(Streamer.remove_socket("stream:topic1"))
      assert_called(Streamer.add_socket("stream:replacement", nil))
    end
  end

  for topic <- [nil, "", 42] do
    test "rejects an unresolved topic #{inspect(topic)} without registration" do
      with_mock Streamer,
        get_topic: fn _stream, _user, _token, _params -> {:ok, unquote(topic)} end,
        add_socket: fn _topic, _token -> :ok end do
        initial = state()

        assert {:reply, :error, {:text, message}, ^initial} =
                 event(%{"type" => "subscribe", "stream" => "invalid"}, initial)

        assert message =~ "bad_topic"
        refute called(Streamer.add_socket(unquote(topic), nil))
      end
    end
  end

  test "preserves topic authorization failures" do
    with_mock Streamer,
      get_topic: fn _stream, _user, _token, _params -> {:error, :unauthorized} end do
      initial = state()

      assert {:reply, :error, {:text, message}, ^initial} =
               event(%{"type" => "subscribe", "stream" => "private"}, initial)

      assert message =~ "unauthorized"
    end
  end

  test "initialization records and termination cancels its ping timer" do
    with_mock Streamer,
      add_socket: fn _topic, _token -> :ok end,
      remove_socket: fn _topic -> :ok end do
      assert {:ok, initialized} = WebsocketHandler.init(state(["stream:public"]))
      assert is_reference(initialized.timer)
      assert is_integer(Process.read_timer(initialized.timer))
      assert WebsocketHandler.terminate(:normal, initialized) == :ok
      assert Process.read_timer(initialized.timer) == false
      assert_called(Streamer.remove_socket("stream:public"))
    end
  end

  test "ping stores the next timer for termination cleanup" do
    assert {:push, {:ping, ""}, updated} = WebsocketHandler.handle_info(:ping, state())
    assert is_reference(updated.timer)
    assert WebsocketHandler.terminate(:normal, updated) == :ok
    assert Process.read_timer(updated.timer) == false
  end

  test "authentication failure logs no query or websocket-header tokens" do
    Logger.put_process_level(self(), :debug)

    with_mock Token, get_by_token: fn _token -> {:error, :not_found} end do
      info = %{
        params: %{"stream" => "public", "access_token" => "private-query-token"},
        connect_info: %{
          sec_websocket_headers: [{"sec-websocket-protocol", "private-header-token"}]
        }
      }

      log =
        capture_log(fn -> assert WebsocketHandler.connect(info) == {:error, :unauthorized} end)

      assert log =~ "authentication error"
      refute log =~ "private-query-token"
      refute log =~ "private-header-token"
    end
  end

  test "unknown event diagnostics retain type but not other client fields" do
    log =
      capture_log(fn ->
        assert {:ok, _state} =
                 event(
                   %{
                     "type" => "unknown",
                     "token" => "private-client-token",
                     "content" => "private-client-content"
                   },
                   state()
                 )
      end)

    assert log =~ "unknown event type"
    assert log =~ "unknown"
    refute log =~ "private-client-token"
    refute log =~ "private-client-content"
  end

  test "non-scalar event types cannot dump nested credentials" do
    log = capture_log(fn -> event(%{"type" => %{"token" => "nested-private-token"}}, state()) end)
    assert log =~ "invalid"
    refute log =~ "nested-private-token"
  end

  test "malformed JSON and unsupported frames retain diagnostics without payloads" do
    log =
      capture_log(fn ->
        assert {:ok, _state} =
                 WebsocketHandler.handle_in({"private-malformed-input", [opcode: :text]}, state())

        assert {:ok, _state} =
                 WebsocketHandler.handle_in({"private-binary-input", [opcode: :binary]}, state())
      end)

    assert log =~ "non-JSON event"
    assert log =~ "unsupported websocket frame"
    refute log =~ "private-malformed-input"
    refute log =~ "private-binary-input"
  end
end

# End of websocket_subscription_lifetime_test.exs
