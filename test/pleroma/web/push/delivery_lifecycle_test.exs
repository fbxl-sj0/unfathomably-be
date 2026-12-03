# Project: Unfathomably web-push delivery
# File: delivery_lifecycle_test.exs
# Purpose: Cover expired delivery windows and concurrent endpoint retirement.
# Responsibilities: Preserve replacement subscriptions and reject old work.
# Does not contact push services or exercise browser subscription creation.

defmodule Pleroma.Web.Push.DeliveryLifecycleTest do
  use Pleroma.DataCase, async: false

  import Ecto.Query
  import Mock
  import Pleroma.Factory

  alias Pleroma.Notification
  alias Pleroma.Repo
  alias Pleroma.Web.Push.Impl
  alias Pleroma.Web.Push.Subscription
  alias Pleroma.Workers.WebPusherWorker

  @subscription_keys %{
    auth: "8eDyX_uCN0XRhSbY5hs7Hg==",
    p256dh:
      "BCIWgsnyXDv1VkhqL2P7YRBvdeuDnlwAPT2guNhdIoW3IP7GmHh1SMKPLxRf7x8vJy6ZFK3ol2ohgn_-0yP7QQA="
  }

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    Tesla.Mock.mock(fn %{method: :post} -> %Tesla.Env{status: 410} end)
    :ok
  end

  test "retiring an already deleted endpoint succeeds without deleting another subscription" do
    subscription = insert(:push_subscription)
    other = insert(:push_subscription)
    Repo.delete!(subscription)

    assert expired_endpoint(subscription) == :ok
    assert expired_endpoint(subscription) == :ok
    assert Repo.get(Subscription, other.id)
  end

  test "an old endpoint response does not delete its replacement" do
    subscription = insert(:push_subscription)

    replacement =
      subscription
      |> Ecto.Changeset.change(endpoint: "https://example.com/replacement")
      |> Repo.update!()

    assert expired_endpoint(subscription) == :ok
    assert Repo.get!(Subscription, subscription.id).endpoint == replacement.endpoint
  end

  test "an old endpoint response does not delete rotated credentials" do
    subscription = insert(:push_subscription)

    replacement =
      subscription
      |> Ecto.Changeset.change(key_auth: "cmVwbGFjZW1lbnQtYXV0aA==")
      |> Repo.update!()

    assert expired_endpoint(subscription) == :ok
    assert Repo.get!(Subscription, subscription.id).key_auth == replacement.key_auth
  end

  test "expired parent jobs cannot create fresh delivery jobs" do
    job = job("web_push", DateTime.add(DateTime.utc_now(), -86_401, :second))

    assert WebPusherWorker.perform(job) == {:cancel, :push_delivery_expired}
    refute Repo.exists?(from(j in Oban.Job, where: j.worker == ^to_string(WebPusherWorker)))
  end

  test "expired child jobs are cancelled before notification lookup" do
    job = job("web_push_one", DateTime.add(DateTime.utc_now(), -86_401, :second))

    assert WebPusherWorker.perform(job) == {:cancel, :push_delivery_expired}
  end

  test "fresh jobs cannot restart an expired notification's delivery window" do
    for inserted_at <- [
          DateTime.add(DateTime.utc_now(), -86_401, :second),
          NaiveDateTime.add(NaiveDateTime.utc_now(), -86_401, :second)
        ] do
      with_mock Repo, [:passthrough],
        get: fn Notification, _id -> %Notification{inserted_at: inserted_at} end do
        for operation <- ["web_push", "web_push_one"] do
          assert WebPusherWorker.perform(job(operation, DateTime.utc_now())) ==
                   {:cancel, :push_delivery_expired}
        end
      end
    end
  end

  defp expired_endpoint(subscription) do
    Impl.push_message(
      "Expired endpoint fixture",
      %{endpoint: subscription.endpoint, keys: @subscription_keys},
      "BASgACIHpN1GYgzSRp",
      subscription
    )
  end

  defp job(operation, inserted_at) do
    %Oban.Job{
      inserted_at: inserted_at,
      args: %{"op" => operation, "notification_id" => "1", "subscription_id" => 1}
    }
  end
end

# end of delivery_lifecycle_test.exs
