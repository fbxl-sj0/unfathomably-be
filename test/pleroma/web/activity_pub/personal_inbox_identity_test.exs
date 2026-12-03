# Pleroma: A lightweight social networking server
# Copyright (C) 2026 Unfathomably Authors
# SPDX-License-Identifier: AGPL-3.0-only
# File: personal_inbox_identity_test.exs
# Purpose: Exercise local personal-inbox ownership through durable processing.
# Responsibilities: Route authority, delayed identity and final audience checks.
# Does not publish production data or use live federation peers.

defmodule Pleroma.Web.ActivityPub.PersonalInboxIdentityTest do
  use Pleroma.Web.ConnCase
  use Oban.Testing, repo: Pleroma.Repo

  import Pleroma.Factory

  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPubController
  alias Pleroma.Web.ActivityPub.InboxRecipient
  alias Pleroma.Web.Federator
  alias Pleroma.Workers.ReceiverWorker
  alias Pleroma.Workers.SignatureRetryWorker

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :federating], true)

    recipient = insert(:user)
    sender = insert(:user, local: false)
    {:ok, recipient: recipient, sender: sender, data: follow(sender, recipient)}
  end

  for mode <- [:verified, :deferred], state <- [:remote, :inactive, :missing] do
    @tag inbox_mode: mode, recipient_state: state
    test "#{mode} personal inbox refuses #{state} recipient", %{
      sender: sender,
      inbox_mode: mode,
      recipient_state: state
    } do
      recipient =
        case state do
          :remote -> insert(:user, local: false)
          :inactive -> insert(:user, is_active: false)
          :missing -> %User{nickname: "missing-inbox", ap_id: "https://local.example/missing"}
        end

      result = ActivityPubController.inbox(inbox_conn(recipient, mode), follow(sender, recipient))
      assert result.status == if(state == :inactive, do: 400, else: 404)
      assert all_enqueued(worker: ReceiverWorker) == []
      assert all_enqueued(worker: SignatureRetryWorker) == []
    end
  end

  for mode <- [:verified, :deferred], actor_type <- ["Person", "Group", "Service"] do
    @tag inbox_mode: mode
    test "#{mode} accepts owned #{actor_type} inbox without borrowing a signing key", %{
      sender: sender,
      inbox_mode: mode
    } do
      recipient = insert(:user, actor_type: unquote(actor_type), keys: nil)
      result = ActivityPubController.inbox(inbox_conn(recipient, mode), follow(sender, recipient))
      assert result.status == 200

      worker = if mode == :verified, do: ReceiverWorker, else: SignatureRetryWorker
      assert [%{args: args}] = all_enqueued(worker: worker)
      assert args["inbox_recipient_id"] == recipient.id
      assert args["inbox_recipient_ap_id"] == recipient.ap_id
      refute Map.has_key?(args["params"], "nickname")
      refute Map.has_key?(args, "keys")
    end
  end

  test "real personal route persists the URL actor rather than a payload nickname", %{
    conn: conn,
    recipient: recipient,
    data: data
  } do
    other = insert(:user)

    result =
      conn
      |> assign(:valid_signature, true)
      |> assign(:valid_host_header, true)
      |> put_req_header("content-type", "application/activity+json")
      |> post("/users/#{recipient.nickname}/inbox", Map.put(data, "nickname", other.nickname))

    assert result.status == 200
    assert [%{args: args}] = all_enqueued(worker: ReceiverWorker)
    assert args["inbox_recipient_id"] == recipient.id
    assert args["inbox_recipient_ap_id"] == recipient.ap_id
  end

  for mode <- [:verified, :deferred] do
    test "#{mode} shared inbox ignores a payload nickname and forged recipient metadata", %{
      data: data
    } do
      params =
        data
        |> Map.put("nickname", "missing-inbox")
        |> Map.put("inbox_recipient_id", "forged")
        |> Map.put("inbox_recipient_ap_id", "https://remote.example/actor")

      result = ActivityPubController.inbox(inbox_conn(nil, unquote(mode)), params)
      assert result.status == 200

      worker = if unquote(mode) == :verified, do: ReceiverWorker, else: SignatureRetryWorker
      assert [%{args: args}] = all_enqueued(worker: worker)
      refute Map.has_key?(args, "inbox_recipient_id")
      refute Map.has_key?(args, "inbox_recipient_ap_id")
      assert args["params"]["inbox_recipient_id"] == "forged"
      refute Map.has_key?(args["params"], "nickname")
    end
  end

  test "verified shared inbox durably queues a public-only Delete without a local recipient", %{
    sender: sender
  } do
    public = "https://www.w3.org/ns/activitystreams#Public"
    object_id = sender.ap_id <> "/statuses/9"

    params = %{
      "id" => object_id <> "#delete",
      "type" => "Delete",
      "actor" => sender.ap_id,
      "to" => [public],
      "cc" => [],
      "object" => %{"id" => object_id, "type" => "Tombstone"}
    }

    response = ActivityPubController.inbox(inbox_conn(nil, :verified), params)

    assert response.status == 200
    assert [%{args: args}] = all_enqueued(worker: ReceiverWorker)
    assert args["params"]["type"] == "Delete"
    assert args["params"]["to"] == [public]
    assert args["params"]["object"]["id"] == object_id
    refute Map.has_key?(args, "inbox_recipient_id")
    refute Map.has_key?(args, "inbox_recipient_ap_id")
  end

  test "verified personal route still rejects an unaddressed activity", %{
    recipient: recipient,
    sender: sender
  } do
    other = insert(:user)
    result = ActivityPubController.inbox(inbox_conn(recipient, :verified), follow(sender, other))
    assert result.status == 400
    assert all_enqueued(worker: ReceiverWorker) == []
  end

  test "host mismatch is not repaired by recipient routing", %{recipient: recipient, data: data} do
    conn = recipient |> inbox_conn(:verified) |> assign(:valid_host_header, false)
    assert ActivityPubController.inbox(conn, data).status == 400
    assert all_enqueued(worker: ReceiverWorker) == []
  end

  test "JSON safety runs before removing a routing-shaped body field", %{data: data} do
    params = Map.put(data, "nickname", "bad" <> <<0>>)
    assert ActivityPubController.inbox(inbox_conn(nil, :verified), params).status == 400
    assert all_enqueued(worker: ReceiverWorker) == []
  end

  test "job context is copied only from trusted outer request keys", %{recipient: recipient} do
    context = context(recipient)
    request = %{params: Map.new(context, fn {key, value} -> {Atom.to_string(key), value} end)}
    assert InboxRecipient.job_context(request) == %{}
    assert InboxRecipient.job_context(context)["inbox_recipient_id"] == recipient.id
  end

  test "eligible personal recipients do not collapse into one uniqueness slot", %{
    recipient: recipient,
    data: data
  } do
    other = insert(:user)
    params = Map.put(data, "to", [recipient.ap_id, other.ap_id])

    for user <- [recipient, other] do
      assert {:ok, _job} =
               Federator.incoming_ap_doc(
                 Map.merge(context(user), %{params: params, req_headers: []})
               )
    end

    assert length(all_enqueued(worker: ReceiverWorker)) == 2
  end

  for change <- [:inactive, :remote, :changed_actor, :deleted] do
    test "both workers reject a #{change} queued recipient before side effects", %{
      recipient: recipient,
      data: data
    } do
      args = queued_args(recipient, data)
      mutate_recipient(recipient, unquote(change))
      assert {:cancel, :invalid_inbox_recipient} = ReceiverWorker.perform(%Oban.Job{args: args})

      assert {:cancel, :invalid_inbox_recipient} =
               SignatureRetryWorker.perform(%Oban.Job{args: retry_args(args)})
    end
  end

  test "malformed or incomplete durable identity never becomes a shared inbox", %{data: data} do
    for metadata <- [
          %{"inbox_recipient_id" => "not-an-id"},
          %{"inbox_recipient_ap_id" => "https://local.example/actor"},
          %{
            "inbox_recipient_id" => %{},
            "inbox_recipient_ap_id" => "https://local.example/actor"
          },
          %{"inbox_recipient_id" => nil, "inbox_recipient_ap_id" => ""},
          %{
            "inbox_recipient_id" => "not-an-id",
            "inbox_recipient_ap_id" => "https://local.example/actor"
          },
          %{
            "inbox_recipient_id" => String.duplicate("Z", 80),
            "inbox_recipient_ap_id" => "https://local.example/actor"
          }
        ] do
      args = Map.merge(%{"op" => "incoming_ap_doc", "params" => data}, metadata)
      assert {:cancel, :invalid_inbox_recipient} = ReceiverWorker.perform(%Oban.Job{args: args})
    end
  end

  test "nickname reuse cannot inherit a queued actor identity", %{
    recipient: recipient,
    data: data
  } do
    args = queued_args(recipient, data)
    old_nickname = recipient.nickname
    Repo.delete!(recipient)
    insert(:user, nickname: old_nickname)
    assert {:cancel, :invalid_inbox_recipient} = ReceiverWorker.perform(%Oban.Job{args: args})
  end

  test "deferred final document must address the selected personal recipient", %{
    recipient: recipient,
    sender: sender,
    data: data
  } do
    args = queued_args(recipient, data)
    assert {:ok, prepared} = InboxRecipient.prepare(args, sender, data)
    assert prepared["object"] == recipient.ap_id
    other = insert(:user)

    assert {:error, :inbox_recipient_not_addressed} =
             InboxRecipient.prepare(args, sender, follow(sender, other))
  end

  test "final document also rechecks identity after authentication delay", %{
    recipient: recipient,
    sender: sender,
    data: data
  } do
    args = queued_args(recipient, data)
    assert :ok = InboxRecipient.validate(args)
    mutate_recipient(recipient, :inactive)
    assert {:error, :invalid_inbox_recipient} = InboxRecipient.prepare(args, sender, data)
  end

  test "legacy retry path recovers a local recipient and checks addressing", %{
    recipient: recipient,
    sender: sender,
    data: data
  } do
    args = %{"request_path" => "/users/#{recipient.nickname}/inbox"}
    assert :ok = InboxRecipient.validate(args)
    assert {:ok, _params} = InboxRecipient.prepare(args, sender, data)

    assert {:error, :inbox_recipient_not_addressed} =
             InboxRecipient.prepare(args, sender, follow(sender, insert(:user)))

    mutate_recipient(recipient, :inactive)
    assert {:error, :invalid_inbox_recipient} = InboxRecipient.validate(args)
  end

  test "legacy remote or missing personal retry paths cannot be treated as shared" do
    remote = insert(:user, local: false)

    for nickname <- [remote.nickname, "missing-inbox", ""] do
      assert {:error, :invalid_inbox_recipient} =
               InboxRecipient.validate(%{"request_path" => "/users/#{nickname}/inbox"})
    end
  end

  test "shared and legacy identity-free jobs preserve their existing document", %{
    sender: sender,
    data: data
  } do
    assert :ok = InboxRecipient.validate(%{})
    assert {:ok, ^data} = InboxRecipient.prepare(%{"request_path" => "/inbox"}, sender, data)
  end

  test "malformed remote actor ports return not found without a URI exception", %{conn: conn} do
    remote = insert(:user, local: false, ap_id: "https://remote.example:bad/users/actor")

    assert {:error, :not_found} =
             ActivityPubController.user(conn, %{"nickname" => remote.nickname})
  end

  test "credential-bearing remote actor redirects are refused", %{conn: conn} do
    remote = insert(:user, local: false, ap_id: "https://user:secret@remote.example/actor")

    assert {:error, :not_found} =
             ActivityPubController.user(conn, %{"nickname" => remote.nickname})
  end

  test "valid remote actor redirect preserves the canonical query-bearing URL", %{conn: conn} do
    remote = insert(:user, local: false, ap_id: "https://remote.example/actor?key=opaque")
    response = ActivityPubController.user(conn, %{"nickname" => remote.nickname})
    assert response.status == 302
    assert get_resp_header(response, "location") == [remote.ap_id]
  end

  defp follow(sender, recipient) do
    %{
      "id" => sender.ap_id <> "/follow/" <> Ecto.UUID.generate(),
      "type" => "Follow",
      "actor" => sender.ap_id,
      "object" => recipient.ap_id,
      "to" => [recipient.ap_id],
      "cc" => []
    }
  end

  defp inbox_conn(recipient, mode) do
    conn =
      build_conn()
      |> assign(:valid_signature, mode == :verified)
      |> assign(:valid_host_header, true)

    case recipient do
      nil ->
        %{conn | method: "POST", request_path: "/inbox", path_params: %{}}

      %User{} ->
        %{
          conn
          | method: "POST",
            request_path: "/users/#{recipient.nickname}/inbox",
            path_params: %{"nickname" => recipient.nickname}
        }
    end
  end

  defp context(user), do: %{inbox_recipient_id: user.id, inbox_recipient_ap_id: user.ap_id}

  defp queued_args(user, params) do
    user
    |> context()
    |> InboxRecipient.job_context()
    |> Map.merge(%{"op" => "incoming_ap_doc", "params" => params})
  end

  defp retry_args(args) do
    Map.merge(args, %{
      "op" => "incoming_failed_signature_ap_doc",
      "method" => "POST",
      "req_headers" => [],
      "request_path" => "/inbox",
      "query_string" => ""
    })
  end

  defp mutate_recipient(user, :deleted), do: Repo.delete!(user)

  defp mutate_recipient(user, change) do
    changes =
      case change do
        :inactive -> [is_active: false]
        :remote -> [local: false]
        :changed_actor -> [ap_id: user.ap_id <> "/changed"]
      end

    user |> Ecto.Changeset.change(changes) |> Repo.update!()
  end
end

# end of personal_inbox_identity_test.exs
