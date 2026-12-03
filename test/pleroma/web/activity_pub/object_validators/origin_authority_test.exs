# Project: Unfathomably ActivityPub authority
# File: origin_authority_test.exs
# Purpose: Exercise complete HTTP-origin boundaries and native compatibility.
# Responsibilities: Reject cross-service authority, preserve default-port aliases
# and prove that explicit local moderation still has its separate privilege.
# Does not publish content, resolve public DNS or emulate transport signatures.
defmodule Pleroma.Web.ActivityPub.ObjectValidators.OriginAuthorityTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Object.Containment
  alias Pleroma.Web.ActivityPub.ObjectValidators.CommonValidations
  alias Pleroma.Web.ActivityPub.ObjectValidators.CreateGenericValidator
  alias Pleroma.Web.ActivityPub.ObjectValidators.DeleteValidator

  import Ecto.Changeset
  import Pleroma.Factory

  require Pleroma.Constants

  @blocked_origins [
    {"HTTP actor and HTTPS object", "http://peer.example/users/alice",
     "https://peer.example/objects/1"},
    {"HTTPS actor and HTTP object", "https://peer.example/users/alice",
     "http://peer.example/objects/1"},
    {"two explicit services", "https://peer.example:8443/users/alice",
     "https://peer.example:9443/objects/1"},
    {"default and non-default port", "https://peer.example/users/alice",
     "https://peer.example:8443/objects/1"},
    {"HTTPS served on the HTTP port", "https://peer.example:80/users/alice",
     "https://peer.example/objects/1"},
    {"unsupported scheme", "ftp://peer.example/users/alice", "ftp://peer.example/objects/1"},
    {"scheme-relative IDs", "//peer.example/users/alice", "//peer.example/objects/1"},
    {"credential-bearing actor", "https://mallory@peer.example/users/alice",
     "https://peer.example/objects/1"},
    {"credential-bearing object", "https://peer.example/users/alice",
     "https://mallory@peer.example/objects/1"},
    {"control byte", "https://peer.example/users/alice\n", "https://peer.example/objects/1"},
    {"unusable port", "https://peer.example:70000/users/alice",
     "https://peer.example:70000/objects/1"},
    {"different host", "https://peer.example/users/alice", "https://other.example/objects/1"}
  ]

  for {label, actor, object} <- @blocked_origins do
    test "authority refuses #{label}" do
      actor = unquote(actor)
      object = unquote(object)

      assert Containment.contain_origin(object, %{"actor" => actor}) == :error
      assert Containment.contain_origin_from_id(object, %{"id" => actor}) == :error

      assert Containment.contain_child(%{
               "object" => %{"id" => object, "attributedTo" => actor}
             }) == :error

      refute CommonValidations.same_domain?(reference_changeset(actor, object))
      refute CommonValidations.same_domain?(reference_changeset(actor, %{"id" => object}))

      refute reference_changeset(actor, object)
             |> CommonValidations.validate_host_match([:actor, :object])
             |> Map.fetch!(:valid?)

      refute create_changeset(actor, object)
             |> CreateGenericValidator.validate_object_containment()
             |> Map.fetch!(:valid?)
    end
  end

  @compatible_origins [
    {"normal same-origin paths", "https://peer.example/users/alice",
     "https://peer.example/events/1"},
    {"explicit HTTPS default port", "https://peer.example:443/users/alice",
     "https://peer.example/objects/1"},
    {"explicit HTTP default port", "http://peer.example/users/alice",
     "http://peer.example:80/objects/1"},
    {"same non-default port", "https://peer.example:8443/users/alice",
     "https://peer.example:8443/objects/1"},
    {"case-insensitive DNS and scheme", "HTTPS://PEER.example/users/alice",
     "https://peer.EXAMPLE/objects/1?format=json#item"}
  ]

  for {label, actor, object} <- @compatible_origins do
    test "authority preserves #{label}" do
      actor = unquote(actor)
      object = unquote(object)

      assert Containment.contain_origin(object, %{"actor" => actor}) == :ok
      assert Containment.contain_origin_from_id(object, %{"id" => actor}) == :ok

      assert Containment.contain_child(%{
               "object" => %{"id" => object, "attributedTo" => actor}
             }) == :ok

      assert CommonValidations.same_domain?(reference_changeset(actor, object))
      assert CommonValidations.same_domain?(reference_changeset(actor, %{"id" => object}))

      assert reference_changeset(actor, object)
             |> CommonValidations.validate_host_match([:actor, :object])
             |> Map.fetch!(:valid?)

      assert create_changeset(actor, object)
             |> CreateGenericValidator.validate_object_containment()
             |> Map.fetch!(:valid?)
    end
  end

  test "malformed reference values are refused without exceptions" do
    for malformed <- [nil, 123, [], %{}, <<255>>, "https://[invalid/"] do
      assert Containment.contain_origin(malformed, %{
               "actor" => "https://peer.example/users/alice"
             }) == :error

      refute CommonValidations.same_domain?(
               reference_changeset("https://peer.example/users/alice", malformed)
             )
    end
  end

  test "idless pin activities use the pinned object's complete origin" do
    assert Containment.contain_origin_from_id("https://peer.example/featured", %{
             "object" => "https://peer.example:443/objects/1"
           }) == :ok

    assert Containment.contain_origin_from_id("https://peer.example/featured", %{
             "object" => "https://peer.example:8443/objects/1"
           }) == :error

    assert Containment.contain_origin_from_id(nil, %{
             "object" => "https://peer.example/objects/1"
           }) == :error
  end

  for {label, actor_id} <- [
        {"scheme", "http://peer.example/users/alice"},
        {"port", "https://peer.example:8443/users/alice"}
      ] do
    test "stored owner claims cannot authorize a Delete across #{label}" do
      actor =
        insert(:user,
          local: false,
          ap_id: unquote(actor_id),
          follower_address: unquote(actor_id) <> "/followers"
        )

      object =
        insert(:note,
          data: %{
            "id" => "https://peer.example/objects/origin-delete",
            "type" => "Note",
            "actor" => actor.ap_id,
            "attributedTo" => actor.ap_id,
            "to" => [Pleroma.Constants.as_public()],
            "cc" => []
          }
        )

      changeset =
        DeleteValidator.cast_and_validate(%{
          "id" => actor.ap_id <> "/delete/1",
          "type" => "Delete",
          "actor" => actor.ap_id,
          "object" => object.data["id"],
          "to" => [Pleroma.Constants.as_public()],
          "cc" => []
        })

      refute changeset.valid?
      assert {:actor, {"is not allowed to modify object", []}} in changeset.errors
    end
  end

  test "explicit local message moderation does not depend on a shared origin" do
    clear_config([:instance, :admin_privileges], [:messages_delete])
    actor = insert(:user, local: true, is_admin: true)

    assert reference_changeset(actor.ap_id, "https://peer.example/objects/1")
           |> CommonValidations.validate_modification_rights(:messages_delete)
           |> Map.fetch!(:valid?)
  end

  defp reference_changeset(actor, object) do
    {%{}, %{actor: :any, object: :any}}
    |> change(%{actor: actor, object: object})
  end

  defp create_changeset(actor, object) do
    change(%CreateGenericValidator{}, %{actor: actor, object: object})
  end
end

# end of origin_authority_test.exs
