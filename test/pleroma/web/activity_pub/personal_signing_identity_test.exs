# Pleroma: A lightweight social networking server
# Copyright (C) 2026 Unfathomably Authors
# SPDX-License-Identifier: AGPL-3.0-only
# File: personal_signing_identity_test.exs
# Purpose: Prove personal publication never borrows an unrelated actor's key.
# Responsibilities: Wire signer identity and missing/remote actor key refusal.
# Does not contact external inboxes or add portable-inbox forwarding.

defmodule Pleroma.Web.ActivityPub.PersonalSigningIdentityTest do
  use Pleroma.Web.ConnCase

  import Pleroma.Factory
  import Tesla.Mock

  alias Pleroma.Signature
  alias Pleroma.Web.ActivityPub.Publisher

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :federating], true)
    :ok
  end

  test "missing personal keys do not fall back to an unrelated keyed local actor" do
    insert(:user, actor_type: "Service")
    actor = insert(:user, keys: nil)
    owner = self()

    mock(fn
      %{method: :post} = env ->
        send(owner, {:unexpected_delivery, env})
        {:ok, %Tesla.Env{status: 202}}

      _metadata_request ->
        {:ok, %Tesla.Env{status: 404, body: ""}}
    end)

    assert {:cancel, :invalid_signing_key} = Publisher.publish_one(delivery(actor))
    refute_receive {:unexpected_delivery, _env}
  end

  test "a cached remote actor cannot borrow the server publication identity" do
    insert(:user, actor_type: "Service")
    actor = insert(:user, local: false)
    owner = self()

    mock(fn
      %{method: :post} = env ->
        send(owner, {:unexpected_delivery, env})
        {:ok, %Tesla.Env{status: 202}}

      _metadata_request ->
        {:ok, %Tesla.Env{status: 404, body: ""}}
    end)

    assert {:cancel, :remote_actor_cannot_publish} = Publisher.publish_one(delivery(actor))
    refute_receive {:unexpected_delivery, _env}
  end

  test "legacy and modern signing name only the supplied personal actor" do
    actor = insert(:user)
    other = insert(:user, actor_type: "Service")
    target = "https://remote.example/inbox"

    legacy = Signature.sign(actor, %{"date" => Signature.signed_date()})
    assert legacy =~ ~s(keyId="#{actor.ap_id}#main-key")
    refute legacy =~ ~s(keyId="#{other.ap_id}#main-key")

    assert {:ok, headers} =
             Signature.sign_rfc9421(actor, "POST", target, %{"date" => Signature.signed_date()})

    {_name, input} =
      Enum.find(headers, fn {name, _value} -> String.downcase(name) == "signature-input" end)

    assert input =~ ~s(keyid="#{actor.ap_id}#main-key")
    refute input =~ ~s(keyid="#{other.ap_id}#main-key")
  end

  defp delivery(actor) do
    %{
      inbox: "https://remote.example/inbox",
      json: Jason.encode!(%{"type" => "Create"}),
      actor: actor,
      id: actor.ap_id <> "/activities/" <> Ecto.UUID.generate()
    }
  end
end

# end of personal_signing_identity_test.exs
