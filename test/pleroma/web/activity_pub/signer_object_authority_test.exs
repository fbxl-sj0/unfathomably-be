# Unfathomably BE - signer_object_authority_test.exs
# Verifies the boundary between a resolved signer, envelope and object author.
# Covers post-verification authority, not cryptographic signature algorithms,
# remote key discovery or production delivery.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.SignerObjectAuthorityTest do
  use Pleroma.Web.ConnCase, async: false

  alias Pleroma.Web.ActivityPub.ObjectValidators.CreateGenericValidator
  alias Pleroma.Web.Plugs.MappedSignatureToIdentityPlug

  import Pleroma.Factory

  test "a resolved separate-key signer may act only as its own envelope actor" do
    signer = insert(:user, local: false, ap_id: "https://authority.example/users/alice")
    victim = insert(:user, local: false, ap_id: "https://authority.example/users/bob")

    for actor <- [signer.ap_id, %{"id" => signer.ap_id}] do
      conn = mapped(signer, actor)
      assert conn.assigns.valid_signature
      assert conn.assigns.user.id == signer.id
    end

    conn = mapped(signer, victim.ap_id)
    refute conn.assigns.valid_signature
    refute Map.has_key?(conn.assigns, :user)
  end

  test "matching signer and envelope do not authorize another same-host object author" do
    signer = insert(:user, local: false, ap_id: "https://authority.example/users/alice")
    victim = "https://authority.example/users/bob"
    assert mapped(signer, signer.ap_id).assigns.user.id == signer.id

    changeset =
      authority_changeset(signer.ap_id, "https://authority.example/posts/1")
      |> CreateGenericValidator.validate_actors_match(%{"attributedTo" => victim})

    refute changeset.valid?
    assert Keyword.has_key?(changeset.errors, :actor)
  end

  test "matching signer and author do not authorize a foreign-origin object id" do
    signer = insert(:user, local: false, ap_id: "https://authority.example/users/alice")
    assert mapped(signer, signer.ap_id).assigns.user.id == signer.id

    changeset =
      authority_changeset(signer.ap_id, "https://foreign.example/posts/1")
      |> CreateGenericValidator.validate_actors_match(%{"attributedTo" => signer.ap_id})
      |> CreateGenericValidator.validate_object_containment()

    refute changeset.valid?
    assert Keyword.has_key?(changeset.errors, :object)
  end

  defp mapped(signer, actor) do
    build_conn(:post, "/inbox", %{"actor" => actor})
    |> put_req_header("signature", ~s|keyId="https://authority.example/keys/alice"|)
    |> assign(:valid_signature, true)
    |> assign(:actor_id, signer.ap_id)
    |> MappedSignatureToIdentityPlug.call(%{})
  end

  defp authority_changeset(actor, object) do
    Ecto.Changeset.cast(
      {%{}, %{actor: :string, object: :string}},
      %{actor: actor, object: object},
      [:actor, :object]
    )
  end
end

# end of signer_object_authority_test.exs
