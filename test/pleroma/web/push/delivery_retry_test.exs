# Unfathomably Web Push delivery regression tests
# File: delivery_retry_test.exs
# Purpose: protect endpoint policy, independent retries and subscription retention.
# These tests use isolated fixtures and mocked transports, never production pushes.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.Push.DeliveryRetryTest do
  use Pleroma.DataCase

  alias Pleroma.HTTP.WebPush
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.Utils
  alias Pleroma.Web.Push.Impl
  alias Pleroma.Web.Push.RetryAfter
  alias Pleroma.Web.Push.Subscription
  alias Pleroma.Workers.WebPusherWorker

  import ExUnit.CaptureLog
  import Mock
  import Pleroma.Factory

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    actor = insert(:user)
    recipient = insert(:user)

    activity =
      insert(:activity,
        actor: actor.ap_id,
        recipients: [recipient.ap_id],
        data: %{
          "id" => Utils.generate_activity_id(),
          "type" => "Follow",
          "actor" => actor.ap_id,
          "object" => recipient.ap_id
        }
      )

    notification =
      insert(:notification, user: recipient, activity: activity, type: "follow")
      |> Repo.preload([:activity, :user])

    subscription =
      insert(:push_subscription,
        user: recipient,
        data: %{"alerts" => %{"follow" => true}}
      )

    %{notification: notification, subscription: subscription, recipient: recipient}
  end

  test "429 preserves the subscription and honors Retry-After", %{subscription: subscription} do
    with_mock WebPushEncryption,
      send_web_push: fn _, _, _ ->
        {:ok, %Tesla.Env{status: 429, headers: [{"retry-after", "120"}]}}
      end do
      assert Impl.push_message("payload", %{}, nil, subscription) == {:snooze, 120}
      assert Repo.get(Subscription, subscription.id)
    end
  end

  test "payload and authorization failures do not revoke subscriptions", %{
    subscription: subscription
  } do
    for status <- [400, 401, 403, 413] do
      with_mock WebPushEncryption,
        send_web_push: fn _, _, _ -> {:ok, %Tesla.Env{status: status}} end do
        capture_log(fn ->
          assert Impl.push_message("payload", %{}, nil, subscription) == {:error, {:http, status}}
        end)

        assert Repo.get(Subscription, subscription.id)
      end
    end
  end

  test "404 and 410 remove only the expired subscription", %{recipient: recipient} do
    other = insert(:push_subscription, user: recipient)

    for status <- [404, 410] do
      expired = insert(:push_subscription, user: recipient)

      with_mock WebPushEncryption,
        send_web_push: fn _, _, _ -> {:ok, %Tesla.Env{status: status}} end do
        assert Impl.push_message("payload", %{}, nil, expired) == :ok
        refute Repo.get(Subscription, expired.id)
        assert Repo.get(Subscription, other.id)
      end
    end
  end

  test "repeated fanout reuses per-subscription jobs without queuing payload secrets", %{
    notification: notification,
    recipient: recipient,
    subscription: first
  } do
    second = insert(:push_subscription, user: recipient, data: %{"alerts" => %{"follow" => true}})

    assert {:ok, jobs} = Impl.enqueue(notification)

    assert Enum.sort(Enum.map(jobs, & &1.args["subscription_id"])) ==
             Enum.sort([first.id, second.id])

    assert Enum.all?(
             jobs,
             &(Enum.sort(Map.keys(&1.args)) == ["notification_id", "op", "subscription_id"])
           )

    assert {:ok, repeated} = Impl.enqueue(notification)
    assert Enum.sort(Enum.map(repeated, & &1.id)) == Enum.sort(Enum.map(jobs, & &1.id))
  end

  test "fanout only queues the newest subscriptions for a legacy account", %{
    notification: notification,
    recipient: recipient,
    subscription: original
  } do
    newest =
      insert_list(Subscription.account_limit(), :push_subscription,
        user: recipient,
        data: %{"alerts" => %{"follow" => true}}
      )

    assert {:ok, jobs} = Impl.enqueue(notification)

    assert Enum.sort(Enum.map(jobs, & &1.args["subscription_id"])) ==
             Enum.sort(Enum.map(newest, & &1.id))

    assert Repo.get(Subscription, original.id)
  end

  test "only the failed subscription is retried", %{
    notification: notification,
    recipient: recipient,
    subscription: first
  } do
    second =
      insert(:push_subscription,
        user: recipient,
        endpoint: "https://push.example/second",
        data: %{"alerts" => %{"follow" => true}}
      )

    pid = self()

    with_mock WebPushEncryption,
      send_web_push: fn _, sub, _ ->
        send(pid, {:delivered_to, sub.endpoint})

        if sub.endpoint == second.endpoint,
          do: {:ok, %Tesla.Env{status: 429, headers: [{"retry-after", "120"}]}},
          else: {:ok, %Tesla.Env{status: 201}}
      end do
      assert WebPusherWorker.perform(delivery_job(notification, first)) == :ok
      assert WebPusherWorker.perform(delivery_job(notification, second)) == {:snooze, 120}
      assert_receive {:delivered_to, first_endpoint}
      assert first_endpoint == first.endpoint
      assert_receive {:delivered_to, second_endpoint}
      assert second_endpoint == second.endpoint
      refute_receive {:delivered_to, _}
    end

    with_mock WebPushEncryption,
      send_web_push: fn _, sub, _ ->
        send(pid, {:delivered_to, sub.endpoint})
        {:ok, %Tesla.Env{status: 201}}
      end do
      assert WebPusherWorker.perform(delivery_job(notification, second)) == :ok
      assert_receive {:delivered_to, second_endpoint}
      assert second_endpoint == second.endpoint
      refute_receive {:delivered_to, _}
    end
  end

  test "a disabled subscription is not delivered", %{
    notification: notification,
    subscription: subscription
  } do
    subscription |> Ecto.Changeset.change(data: %{"alerts" => %{}}) |> Repo.update!()

    assert WebPusherWorker.perform(delivery_job(notification, subscription)) ==
             {:cancel, :subscription_not_available}
  end

  test "a transient database exception is not mistaken for a deleted notification", %{
    notification: notification
  } do
    with_mock Repo, [:passthrough],
      get: fn _, _ -> raise "database temporarily unavailable" end do
      assert_raise RuntimeError, "database temporarily unavailable", fn ->
        WebPusherWorker.perform(%Oban.Job{
          args: %{"op" => "web_push", "notification_id" => notification.id}
        })
      end
    end
  end

  test "stale delivery jobs expire instead of snoozing forever", %{
    notification: notification,
    subscription: subscription
  } do
    job = %{
      delivery_job(notification, subscription)
      | inserted_at: DateTime.add(DateTime.utc_now(), -86_401)
    }

    assert WebPusherWorker.perform(job) == {:cancel, :push_delivery_expired}
  end

  test "Retry-After supports seconds and HTTP dates within a bounded delay" do
    now = ~U[2026-10-02 12:00:00Z]
    assert RetryAfter.seconds([{"Retry-After", "120"}], now) == 120
    assert RetryAfter.seconds([{"retry-after", "Fri, 02 Oct 2026 12:02:00 GMT"}], now) == 120
    assert RetryAfter.seconds([{"retry-after", "0"}], now) == 1
    assert RetryAfter.seconds([{"retry-after", "Fri, 02 Oct 2026 11:00:00 GMT"}], now) == 1
    assert RetryAfter.seconds([{"retry-after", "999999999999999"}], now) == 86_400
    assert RetryAfter.seconds([{"retry-after", "-1"}], now) == 60
    assert RetryAfter.seconds([{"retry-after", "invalid"}], now) == 60
    assert RetryAfter.seconds([{"retry-after", String.duplicate("9", 129)}], now) == 60
    assert RetryAfter.seconds([], now) == 60
  end

  test "delivery rejects legacy non-HTTPS or credential-bearing endpoints" do
    with_mock Pleroma.HTTP, [:passthrough],
      post: fn _, _, _, _ -> flunk("unsafe endpoint reached HTTP") end do
      for endpoint <- [
            "http://push.example/path",
            "https://user:secret@push.example/path",
            "https://push.example:0/path",
            "invalid",
            nil
          ] do
        assert WebPush.post(endpoint, "payload", %{}) == {:error, :invalid_push_endpoint}
      end
    end
  end

  test "delivery cannot opt out of the public-address policy" do
    with_mock Pleroma.HTTP, [:passthrough],
      post: fn url, _, _, options ->
        assert url == "https://push.example/path"
        assert options[:public_only] == true
        {:ok, %Tesla.Env{status: 201}}
      end do
      assert {:ok, _} =
               WebPush.post("https://push.example/path", "payload", %{}, public_only: false)
    end
  end

  defp delivery_job(notification, subscription) do
    %Oban.Job{
      args: %{
        "op" => "web_push_one",
        "notification_id" => notification.id,
        "subscription_id" => subscription.id
      }
    }
  end
end

# end of delivery_retry_test.exs
