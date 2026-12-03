# Project: Unfathomably BE notification delivery policy
# File: delivery_policy_test.exs
# Purpose: Check queued and streamed notifications against current recipients.
# Responsibilities: Stale staff roles, account state, and preserved active delivery.
# This file does not contact real push endpoints or create production social data.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Notification.DeliveryPolicyTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Notification
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.Push.Impl
  alias Pleroma.Web.Push.Subscription
  alias Pleroma.Web.Streamer
  alias Pleroma.Workers.WebPusherWorker

  import Pleroma.Factory
  import Mock

  setup do
    clear_config([:instance, :admin_privileges], [:reports_manage_reports])
    clear_config([:instance, :moderator_privileges], [:reports_manage_reports])
    # Isolate delivery authorization from unrelated thread-containment policy.
    clear_config([:instance, :skip_thread_containment], true)
    :ok
  end

  defp mention_fixture(options \\ []) do
    user = insert(:user, options)
    actor = insert(:user)
    {:ok, activity} = CommonAPI.post(actor, %{status: "Private fixture notification"})
    {:created, notification} = Notification.persist_notification(activity, user, "mention")
    token = insert(:oauth_token, user: user)

    subscription =
      Repo.insert!(%Subscription{
        user_id: user.id,
        token_id: token.id,
        endpoint: "https://push.example.invalid/fixture",
        key_auth: "fixture-auth",
        key_p256dh: "fixture-key",
        data: %{"alerts" => %{"mention" => true, "pleroma:report" => true}}
      })

    User.get_cached_by_id(user.id)
    {user, notification, subscription}
  end

  defp report_fixture do
    user = insert(:user, is_admin: true)
    actor = insert(:user)
    target = insert(:user)

    {:ok, report} =
      CommonAPI.report(actor, %{
        account_id: target.id,
        comment: "Private fixture report",
        status_ids: []
      })

    {:created, notification} = Notification.persist_notification(report, user, "pleroma:report")
    User.get_cached_by_id(user.id)
    {user, notification}
  end

  defp change_account(user, fields) do
    # Leave the original struct/cache stale to model another HA node's session.
    user |> Ecto.Changeset.change(fields) |> Repo.update!()
  end

  defp with_push_stub(fun) do
    owner = self()

    with_mock WebPushEncryption,
      send_web_push: fn body, _subscription, _key ->
        send(owner, {:fixture_push, Jason.decode!(body)})
        {:ok, %{status: 201}}
      end do
      fun.()
    end
  end

  defp push_job(op, notification, subscription \\ nil) do
    args = %{"op" => op, "notification_id" => notification.id}
    args = if subscription, do: Map.put(args, "subscription_id", subscription.id), else: args
    %Oban.Job{args: args, inserted_at: DateTime.utc_now()}
  end

  defp register_notification_socket(user) do
    unless Process.whereis(Streamer.registry()) do
      start_supervised!({Registry, keys: :duplicate, name: Streamer.registry()})
    end

    token = insert(:oauth_token, user: user)
    {:ok, _} = Streamer.add_socket("user:#{user.id}", token)
  end

  test "authorized report viewers still pass notification filtering" do
    {user, notification} = report_fixture()
    refute Streamer.filtered_by_user?(user, notification)
  end

  test "runtime role revocation blocks already queued report rendering" do
    {user, notification} = report_fixture()
    clear_config([:instance, :admin_privileges], [])
    assert Streamer.filtered_by_user?(user, notification)
  end

  test "a stale websocket user does not retain a database-revoked staff role" do
    {user, notification} = report_fixture()
    change_account(user, is_admin: false)
    assert Streamer.filtered_by_user?(user, notification)
  end

  test "a different viewer cannot render a private report notification" do
    {_user, notification} = report_fixture()
    other = insert(:user, is_admin: true)
    assert Streamer.filtered_by_user?(other, notification)
  end

  test "ordinary notifications remain visible to their active local recipient" do
    {user, notification, _subscription} = mention_fixture()
    refute Streamer.filtered_by_user?(user, notification)
  end

  test "a switched-account viewer cannot render the previous owner's notification" do
    {_user, notification, _subscription} = mention_fixture()
    assert Streamer.filtered_by_user?(insert(:user), notification)
  end

  test "a deactivated recipient cannot receive a queued direct push delivery" do
    {user, notification, subscription} = mention_fixture()
    change_account(user, is_active: false)

    with_push_stub(fn ->
      assert Impl.perform(notification, subscription.id) ==
               {:cancel, :notification_recipient_unavailable}

      refute_received {:fixture_push, _}
    end)
  end

  test "a remote cached actor cannot receive a local web push" do
    {_user, notification, subscription} = mention_fixture(local: false)

    with_push_stub(fn ->
      assert Impl.perform(notification, subscription.id) ==
               {:cancel, :notification_recipient_unavailable}

      refute_received {:fixture_push, _}
    end)
  end

  test "a deactivated recipient cannot enqueue fresh subscription deliveries" do
    {user, notification, _subscription} = mention_fixture()
    change_account(user, is_active: false)
    assert Impl.enqueue(notification) == {:cancel, :notification_recipient_unavailable}
  end

  test "a queued child push rechecks recipient account state" do
    {user, notification, subscription} = mention_fixture()
    change_account(user, is_active: false)

    with_push_stub(fn ->
      assert WebPusherWorker.perform(push_job("web_push_one", notification, subscription)) ==
               {:cancel, :notification_recipient_unavailable}

      refute_received {:fixture_push, _}
    end)
  end

  test "a queued parent push rechecks recipient account state" do
    {user, notification, _subscription} = mention_fixture()
    change_account(user, is_active: false)

    assert WebPusherWorker.perform(push_job("web_push", notification)) ==
             {:cancel, :notification_recipient_unavailable}
  end

  test "active local push delivery still reaches its enabled subscription once" do
    {_user, notification, subscription} = mention_fixture()

    with_push_stub(fn ->
      assert Impl.perform(notification, subscription.id) == {:ok, [:ok]}
      assert_received {:fixture_push, %{"notification_id" => id}}
      assert id == notification.id
      refute_received {:fixture_push, _}
    end)
  end

  test "report-typed compatibility rows cannot bypass current role policy" do
    {user, notification, subscription} = mention_fixture(is_admin: true)
    notification = %{notification | type: "pleroma:report"}
    change_account(user, is_admin: false)

    with_push_stub(fn ->
      assert Impl.perform(notification, subscription.id) == {:cancel, :report_privilege_revoked}
      refute_received {:fixture_push, _}
    end)
  end

  test "native Flag notifications do not introduce unsupported web-push alerts" do
    {_user, notification} = report_fixture()
    assert Impl.enqueue(notification) == {:cancel, :unknown_type}
  end

  test "active local report dispatch reaches a registered stream consumer" do
    {user, notification} = report_fixture()
    register_notification_socket(user)
    Streamer.stream_from_cluster("user", notification)
    Streamer.wait_for_test_streams(self())
    assert_received {:render_with_user, _, "notification.json", _, _}
  end

  test "cluster dispatch rejects reports after role revocation" do
    {user, notification} = report_fixture()
    register_notification_socket(user)
    clear_config([:instance, :admin_privileges], [])
    Streamer.stream_from_cluster("user", notification)
    Streamer.wait_for_test_streams(self())
    refute_received {:render_with_user, _, "notification.json", _, _}
  end
end

# End of delivery_policy_test.exs
