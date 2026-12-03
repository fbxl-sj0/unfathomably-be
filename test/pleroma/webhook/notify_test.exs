# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Webhook.NotifyTest do
  use Pleroma.DataCase, async: true
  use Oban.Testing, repo: Pleroma.Repo

  alias Pleroma.Repo
  alias Pleroma.Webhook
  alias Pleroma.Webhook.Notify
  alias Pleroma.Webhook.NotifyWorker

  import Pleroma.Factory

  test "notifies have a valid signature" do
    activity = insert(:report_activity)

    webhook = Webhook.create(%{url: "https://example.com/webhook", events: [:"report.created"]})
    assert {:ok, secret} = Webhook.signing_secret(webhook)

    Tesla.Mock.mock_global(fn %{url: "https://example.com/webhook", body: body, headers: headers} =
                                _ ->
      {"X-Hub-Signature", "sha256=" <> signature} =
        Enum.find(headers, fn {key, _} -> key == "X-Hub-Signature" end)

      assert signature == :crypto.mac(:hmac, :sha256, secret, body) |> Base.encode16(case: :lower)
      %Tesla.Env{status: 200, body: ""}
    end)

    [{:ok, job}] = Notify.trigger_webhooks(activity, :"report.created")
    assert :ok = perform_job(NotifyWorker, job.args)
  end

  test "webhook jobs roll back with the event transaction" do
    user = insert(:user)
    webhook = Webhook.create(%{url: "https://example.com/webhook", events: [:"account.created"]})

    args = %{
      "event" => "account.created",
      "webhook_id" => webhook.id,
      "user_id" => user.id
    }

    assert {:error, :test_rollback} =
             Repo.transaction(fn ->
               assert [{:ok, _job}] = Notify.trigger_webhooks(user, :"account.created")
               Repo.rollback(:test_rollback)
             end)

    refute_enqueued(worker: NotifyWorker, args: args)
  end
end
