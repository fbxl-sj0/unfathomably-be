# Pleroma: A lightweight social networking server
# Copyright (C) 2026 Unfathomably Authors
# SPDX-License-Identifier: AGPL-3.0-only
# File: deferred_inbox_identity_test.exs
# Purpose: Qualify deferred personal inboxes with real HTTP signature checks.
# Responsibilities: Parser digest hand-off, final addressing and pipeline effects.
# Does not contact live peers or mock cryptographic signature verification.

defmodule Pleroma.Workers.DeferredInboxIdentityTest do
  use Pleroma.DataCase, async: false
  use Oban.Testing, repo: Pleroma.Repo

  import Mock
  import Pleroma.Factory
  import Plug.Conn

  alias Ecto.UUID
  alias Pleroma.Activity
  alias Pleroma.GroupMembership
  alias Pleroma.HTTP.MessageSignatures
  alias Pleroma.Notification
  alias Pleroma.Object.Fetcher
  alias Pleroma.Repo
  alias Pleroma.Signature
  alias Pleroma.Web.ActivityPub.ActivityPubController
  alias Pleroma.Web.ActivityPub.InboxRequestContext
  alias Pleroma.Web.Endpoint
  alias Pleroma.Web.MastodonAPI.NotificationView
  alias Pleroma.Web.Plugs.DigestPlug
  alias Pleroma.Web.Plugs.HTTPSignaturePlug
  alias Pleroma.Workers.ReceiverWorker
  alias Pleroma.Workers.SignatureRetryWorker

  @public "https://www.w3.org/ns/activitystreams#Public"
  @context_keys ~w(inbox_digest inbox_content_digest inbox_content_digest_valid)

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :federating], true)
    clear_config([:activitypub, :authorized_fetch_mode], :disabled)

    owner = insert(:user)
    {public_key, public_pem} = public_key(owner.keys)

    sender =
      insert(:user,
        local: false,
        ap_id: "https://sender.example/users/" <> UUID.generate(),
        keys: owner.keys,
        public_key: public_pem
      )

    recipient = insert(:user)
    {:ok, sender: sender, recipient: recipient, public_key: public_key}
  end

  for format <- [:legacy_digest, :legacy_content_digest, :rfc9421] do
    test "#{format} personal delivery survives JSON queue serialization and reaches Pipeline",
         context do
      params = follow(context)
      conn = request(context, params, unquote(format))
      assert Signature.validate_signature(conn)
      job = enqueue(conn, params)
      assert job.args["inbox_content_digest_valid"] == (unquote(format) != :legacy_digest)
      assert job.args["inbox_recipient_id"] == context.recipient.id

      with_mock Signature, [:passthrough],
        refetch_public_key: fn _conn -> {:ok, context.public_key} end do
        assert {:ok, %Activity{} = activity} = SignatureRetryWorker.perform(job)
        assert activity.data["id"] == params["id"]
        assert activity.data["actor"] == context.sender.ap_id
        assert activity.data["object"] == context.recipient.ap_id
        assert Activity.get_by_ap_id(params["id"]).id == activity.id
      end
    end
  end

  test "legacy receiver delegation preserves the trusted digest and recipient context", context do
    params = follow(context)
    job = context |> request(params, :legacy_content_digest) |> enqueue(params)
    job = %{job | args: Map.put(job.args, "op", "incoming_ap_doc")}

    with_mock Signature, [:passthrough],
      refetch_public_key: fn _conn -> {:ok, context.public_key} end do
      assert {:ok, %Activity{}} = ReceiverWorker.perform(job)
      assert Activity.get_by_ap_id(params["id"])
    end
  end

  test "RFC 9421 retry preserves a query-bearing personal request target", context do
    params = follow(context)
    conn = request(context, params, :rfc9421, query: "recipient=opaque")
    assert Signature.validate_signature(conn)
    job = enqueue(conn, params)

    with_mock Signature, [:passthrough],
      refetch_public_key: fn _conn -> {:ok, context.public_key} end do
      assert {:ok, %Activity{}} = SignatureRetryWorker.perform(job)
    end
  end

  test "historical Content-Digest without the computed legacy projection cannot invent proof",
       context do
    params = follow(context)
    job = context |> request(params, :legacy_content_digest) |> enqueue(params)
    headers = Enum.reject(job.args["req_headers"], fn [name, _value] -> name == "digest" end)
    args = job.args |> Map.drop(@context_keys) |> Map.put("req_headers", headers)
    job = %{job | args: args}

    with_mock Signature, [:passthrough],
      refetch_public_key: fn _conn -> {:ok, context.public_key} end do
      assert {:cancel, :invalid_signature} = SignatureRetryWorker.perform(job)
      refute Activity.get_by_ap_id(params["id"])
    end
  end

  for format <- [:legacy_digest, :legacy_content_digest, :rfc9421] do
    test "#{format} historical metadata-free jobs preserve verifier compatibility", context do
      params = follow(context)
      job = context |> request(params, unquote(format)) |> enqueue(params)
      job = %{job | args: Map.drop(job.args, @context_keys)}

      with_mock Signature, [:passthrough],
        refetch_public_key: fn _conn -> {:ok, context.public_key} end do
        assert {:ok, %Activity{}} = SignatureRetryWorker.perform(job)
      end
    end
  end

  for format <- [:legacy_content_digest, :rfc9421] do
    test "#{format} cannot accept a body whose digest the parser rejected", context do
      params = follow(context)
      conn = request(context, params, unquote(format), wrong_digest: true)
      refute conn.assigns.content_digest_valid
      refute Signature.validate_signature(conn)
      job = enqueue(conn, params)

      with_mock Signature, [:passthrough],
        refetch_public_key: fn _conn -> {:ok, context.public_key} end do
        assert {:cancel, :invalid_signature} = SignatureRetryWorker.perform(job)
        refute Activity.get_by_ap_id(params["id"])
      end
    end
  end

  test "HTTP admission still rejects an invalid modern body before the retry queue", context do
    params = follow(context)
    conn = request(context, params, :rfc9421, wrong_digest: true)
    conn = put_private(conn, :phoenix_format, "activity+json")
    result = HTTPSignaturePlug.call(conn, [])
    assert result.halted
    assert result.status == 400
    assert all_enqueued(worker: SignatureRetryWorker) == []
  end

  test "historical retry body evidence survives loss of explicit context fields", context do
    params = follow(context)
    job = context |> request(params, :rfc9421, wrong_digest: true) |> enqueue(params)
    job = %{job | args: Map.drop(job.args, @context_keys)}

    with_mock Signature, [:passthrough],
      refetch_public_key: fn _conn -> {:ok, context.public_key} end do
      assert {:cancel, :invalid_signature} = SignatureRetryWorker.perform(job)
      refute Activity.get_by_ap_id(params["id"])
    end
  end

  test "an earlier authenticated assign cannot bypass the modern body boundary", context do
    conn = context |> request(follow(context), :rfc9421, wrong_digest: true)
    conn = assign(conn, :valid_signature, true)
    result = HTTPSignaturePlug.call(conn, [])
    assert result.halted
    assert result.status == 400
    refute result.assigns.valid_signature
  end

  test "activity JSON cannot forge or replace parser digest metadata", context do
    params =
      context
      |> follow()
      |> Map.merge(%{
        "inbox_digest" => "forged",
        "inbox_content_digest" => "forged",
        "inbox_content_digest_valid" => true
      })

    conn = request(context, params, :rfc9421, wrong_digest: true)
    job = enqueue(conn, params)
    refute job.args["inbox_content_digest_valid"]
    refute job.args["inbox_digest"] == "forged"

    with_mock Signature, [:passthrough],
      refetch_public_key: fn _conn -> {:ok, context.public_key} end do
      assert {:cancel, :invalid_signature} = SignatureRetryWorker.perform(job)
      refute Activity.get_by_ap_id(params["id"])
    end
  end

  test "only compact parser context is stored, not another body or private key", context do
    params = follow(context)
    conn = request(context, params, :legacy_content_digest)
    job = enqueue(conn, params)
    assert byte_size(job.args["inbox_digest"]) < 128
    assert byte_size(job.args["inbox_content_digest"]) < 128
    assert job.args["inbox_content_digest_valid"]
    refute Map.has_key?(job.args, "body")
    refute Map.has_key?(job.args, "raw_body")
    refute Map.has_key?(job.args, "keys")
    assert InboxRequestContext.job_context(%{params: job.args}) == %{}
  end

  test "partial and malformed metadata cancel before key refresh", context do
    params = follow(context)
    job = context |> request(params, :rfc9421) |> enqueue(params)

    malformed = [
      %{"inbox_digest" => "wrong"},
      %{"inbox_content_digest_valid" => "true"},
      %{"inbox_digest" => String.duplicate("A", 129)},
      %{"inbox_digest" => %{}},
      %{"inbox_content_digest" => false}
    ]

    with_mock Signature, [:passthrough],
      refetch_public_key: fn _conn -> flunk("Malformed context reached key refresh") end do
      for fields <- malformed do
        args = Map.merge(job.args, fields)

        assert {:cancel, :invalid_inbox_digest_context} =
                 SignatureRetryWorker.perform(%{job | args: args})
      end

      args = Map.delete(job.args, "inbox_digest")

      assert {:cancel, :invalid_inbox_digest_context} =
               SignatureRetryWorker.perform(%{job | args: args})
    end

    refute Activity.get_by_ap_id(params["id"])
  end

  test "valid-looking digest context does not authorize a tampered signature", context do
    params = follow(context)
    conn = request(context, params, :rfc9421)
    assert Signature.validate_signature(conn)
    job = enqueue(conn, params)

    headers =
      Enum.map(job.args["req_headers"], fn
        ["signature", value] ->
          ["signature", String.replace(value, ~r/:([A-Za-z0-9+\/=]+):/, ":AAAA:")]

        pair ->
          pair
      end)

    with_mock Signature, [:passthrough],
      refetch_public_key: fn _conn -> {:ok, context.public_key} end do
      assert {:cancel, :invalid_signature} =
               SignatureRetryWorker.perform(%{
                 job
                 | args: Map.put(job.args, "req_headers", headers)
               })

      refute Activity.get_by_ap_id(params["id"])
    end
  end

  test "forwarded delivery applies canonical content and canonical recipient addressing",
       context do
    {canonical, forwarded} = forwarded_create(context, true)
    forwarder = remote_signer()
    conn = request(%{context | sender: forwarder}, forwarded, :rfc9421)
    assert Signature.validate_signature(conn)
    job = enqueue(conn, forwarded)

    with_mocks([
      {Signature, [:passthrough],
       [refetch_public_key: fn _conn -> {:ok, context.public_key} end]},
      {Fetcher, [:passthrough],
       [
         fetch_and_contain_remote_object_from_id: fn id ->
           assert id == canonical["id"]
           {:ok, canonical}
         end
       ]}
    ]) do
      assert {:ok, %Activity{} = activity} = SignatureRetryWorker.perform(job)
      assert activity.data["object"] == canonical["object"]["id"]
      object = Pleroma.Object.get_by_ap_id(canonical["object"]["id"])
      assert object.data["content"] == "Origin-authenticated content"
      refute object.data["content"] == forwarded["object"]["content"]
    end
  end

  test "wire addressing cannot grant access absent from the canonical document", context do
    {canonical, forwarded} = forwarded_create(context, false)
    forwarder = remote_signer()
    conn = request(%{context | sender: forwarder}, forwarded, :rfc9421)
    job = enqueue(conn, forwarded)

    with_mocks([
      {Signature, [:passthrough],
       [refetch_public_key: fn _conn -> {:ok, context.public_key} end]},
      {Fetcher, [:passthrough],
       [fetch_and_contain_remote_object_from_id: fn _id -> {:ok, canonical} end]}
    ]) do
      assert {:cancel, :inbox_recipient_not_addressed} = SignatureRetryWorker.perform(job)
      refute Activity.get_by_ap_id(canonical["id"])
    end
  end

  test "recipient deactivation during canonical fetch is caught before Pipeline", context do
    {canonical, forwarded} = forwarded_create(context, true)
    forwarder = remote_signer()

    job =
      context |> Map.put(:sender, forwarder) |> request(forwarded, :rfc9421) |> enqueue(forwarded)

    with_mocks([
      {Signature, [:passthrough],
       [refetch_public_key: fn _conn -> {:ok, context.public_key} end]},
      {Fetcher, [:passthrough],
       [
         fetch_and_contain_remote_object_from_id: fn _id ->
           context.recipient |> Ecto.Changeset.change(is_active: false) |> Repo.update!()
           {:ok, canonical}
         end
       ]}
    ]) do
      assert {:cancel, :invalid_inbox_recipient} = SignatureRetryWorker.perform(job)
      refute Activity.get_by_ap_id(canonical["id"])
    end
  end

  for format <- [:legacy_digest, :legacy_content_digest, :rfc9421] do
    test "#{format} signed group request notifies its owner and survives approval", context do
      group = insert(:user, actor_type: "Group", is_locked: true)
      owner = insert(:user)
      bystander = insert(:user)
      assert {:ok, _} = GroupMembership.ensure_owner(group, owner)
      assert {:ok, _} = GroupMembership.sync_federated_follow(group, bystander, "active")
      context = %{context | recipient: group}
      params = follow(context)
      conn = request(context, params, unquote(format))
      assert Signature.validate_signature(conn)
      job = enqueue(conn, params)

      with_mock Signature, [:passthrough],
        refetch_public_key: fn _conn -> {:ok, context.public_key} end do
        assert {:ok, %Activity{}} = SignatureRetryWorker.perform(job)
      end

      assert %GroupMembership{state: "pending"} = GroupMembership.get(group, context.sender)
      assert [%Notification{type: "follow_request"} = notification] = Notification.for_user(owner)
      assert Notification.for_user(bystander) == []

      rendered = NotificationView.render("show.json", %{notification: notification, for: owner})
      assert rendered.type == "group_follow_request"
      assert rendered.target.id == to_string(group.id)

      grouped =
        NotificationView.render("grouped_index.json", %{notifications: [notification], for: owner})

      assert [%{type: "group_follow_request", target_id: target_id}] = grouped.notification_groups
      assert target_id == to_string(group.id)
      assert Enum.any?(grouped.accounts, &(&1.id == target_id))

      assert {:ok, _follower, %GroupMembership{state: "active"}} =
               GroupMembership.approve(owner, group, context.sender)

      assert Activity.get_by_ap_id(params["id"]).data["state"] == "accept"

      assert %{member: true, requested: false} =
               GroupMembership.relationship(context.sender, group)
    end
  end

  defp follow(context) do
    %{
      "id" => context.sender.ap_id <> "/activities/" <> UUID.generate(),
      "type" => "Follow",
      "actor" => context.sender.ap_id,
      "object" => context.recipient.ap_id,
      "to" => [context.recipient.ap_id],
      "cc" => []
    }
  end

  defp request(context, params, format, opts \\ []) do
    path = "/users/#{context.recipient.nickname}/inbox"
    query = Keyword.get(opts, :query, "")
    target = Endpoint.url() <> path <> if(query == "", do: "", else: "?" <> query)
    body = Jason.encode!(params)
    date = Signature.signed_date()
    legacy = "SHA-256=" <> Base.encode64(:crypto.hash(:sha256, body))
    modern = MessageSignatures.content_digest(body)

    modern =
      if opts[:wrong_digest], do: MessageSignatures.content_digest("another body"), else: modern

    headers = [{"host", authority()}, {"date", date}]

    headers =
      headers ++
        if(format == :legacy_digest, do: [{"digest", legacy}], else: [{"content-digest", modern}])

    signature = sign(context.sender, format, path, query, target, headers)

    conn = Plug.Test.conn("POST", target, body)
    # Cowboy normalizes received field names. Signing returns display-case
    # names, so model the adapter rather than putting those directly in Conn.
    wire_headers =
      Enum.map(headers ++ signature, fn {name, value} ->
        {String.downcase(name), value}
      end)

    conn = %{
      conn
      | req_headers: wire_headers,
        path_params: %{"nickname" => context.recipient.nickname},
        params: params,
        body_params: params
    }

    {:ok, ^body, conn} = DigestPlug.read_body(conn, length: 1_000_000)
    # HTTPSignaturePlug installs this parser-computed projection before any
    # failed verification is queued. It is not the remote's claimed Digest.
    put_req_header(conn, "digest", conn.assigns.digest)
  end

  defp sign(sender, :rfc9421, _path, _query, target, headers) do
    {:ok, signed} = Signature.sign_rfc9421(sender, "POST", target, headers)
    signed
  end

  defp sign(sender, _format, path, query, _target, headers) do
    target = "post " <> path <> if(query == "", do: "", else: "?" <> query)
    signed = headers |> Map.new() |> Map.put("(request-target)", target)
    [{"signature", Signature.sign(sender, signed)}]
  end

  defp enqueue(conn, params) do
    conn = assign(conn, :valid_signature, false)
    assert ActivityPubController.inbox(conn, params).status == 200
    assert [%Oban.Job{} = job] = all_enqueued(worker: SignatureRetryWorker)
    # Oban's JSON boundary turns wire tuples into arrays; exercise that actual
    # representation rather than only a hand-built in-memory worker argument.
    %{job | args: job.args |> Jason.encode!() |> Jason.decode!()}
  end

  defp authority do
    uri = URI.parse(Endpoint.url())
    if uri.port == URI.default_port(uri.scheme), do: uri.host, else: "#{uri.host}:#{uri.port}"
  end

  defp public_key(pem) do
    [entry] = :public_key.pem_decode(pem)

    {:RSAPrivateKey, _version, modulus, exponent, _private, _p1, _p2, _e1, _e2, _coefficient,
     _other} = :public_key.pem_entry_decode(entry)

    key = {:RSAPublicKey, modulus, exponent}
    {key, :public_key.pem_encode([:public_key.pem_entry_encode(:RSAPublicKey, key)])}
  end

  defp remote_signer do
    owner = insert(:user)
    {_key, pem} = public_key(owner.keys)

    insert(:user,
      local: false,
      keys: owner.keys,
      public_key: pem,
      ap_id: "https://forwarder.example/users/" <> UUID.generate()
    )
  end

  defp forwarded_create(context, addressed?) do
    actor = context.sender.ap_id
    object_id = actor <> "/statuses/" <> UUID.generate()
    audience = if addressed?, do: [context.recipient.ap_id, @public], else: [@public]

    canonical = %{
      "id" => actor <> "/activities/" <> UUID.generate(),
      "type" => "Create",
      "actor" => actor,
      "to" => audience,
      "cc" => [],
      "object" => %{
        "id" => object_id,
        "type" => "Note",
        "attributedTo" => actor,
        "to" => audience,
        "cc" => [],
        "content" => "Origin-authenticated content",
        "published" => DateTime.utc_now() |> DateTime.to_iso8601()
      }
    }

    forwarded =
      canonical
      |> Map.put("to", [context.recipient.ap_id, @public])
      |> put_in(["object", "content"], "Untrusted forwarded content")
      |> Map.put("signature", %{
        "type" => "RsaSignature2017",
        "creator" => actor <> "#main-key",
        "created" => DateTime.utc_now() |> DateTime.add(-60, :second) |> DateTime.to_iso8601(),
        "signatureValue" => Base.encode64(:crypto.strong_rand_bytes(256))
      })

    {canonical, forwarded}
  end
end

# end of deferred_inbox_identity_test.exs
