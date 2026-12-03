# Unfathomably BE - signature_named_key_test.exs
# Purpose: Bind real HTTP signatures to the exact key named by a remote actor.
# Responsibilities: Wire signatures, actor ownership and legacy compatibility.
# Does not fetch public peers, change production users or qualify proof transport.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.SignatureNamedKeyTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Keys
  alias Pleroma.NativeSignatureFixture, as: Fixture
  alias Pleroma.Signature
  alias Pleroma.StubbedHTTPSignaturesMock
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.ActorExtensions

  import Mox
  import Pleroma.Factory
  import Plug.Conn

  setup_all do
    {:ok, primary: material(), secondary: material()}
  end

  setup do
    set_mox_global()
    stub(StubbedHTTPSignaturesMock, :validate_conn, &HTTPSignatures.validate_conn/1)
    Tesla.Mock.mock(fn _env -> {:error, :unexpected_external_key_fetch} end)
    :ok
  end

  test "the actor's exact primary RSA key verifies", keys do
    user = actor(keys)

    assert Signature.validate_signature_identity(request(user, keys.primary, "#primary")) ==
             {:ok, user.ap_id}
  end

  test "the actor URI key ID is bound to its sole current RSA key", keys do
    user = actor(keys, fn _actor_id, methods -> methods end, public_key: keys.primary.pem)

    assert Signature.validate_signature_identity(request(user, keys.primary, "")) ==
             {:ok, user.ap_id}

    assert Signature.validate_signature_identity(request(user, keys.secondary, "")) ==
             {:error, :invalid_signature}
  end

  test "the actor URI key ID accepts its bounded current PEM key set", keys do
    user =
      actor(keys, fn _actor_id, methods -> methods end,
        public_key: keys.primary.pem <> keys.secondary.pem
      )

    assert Signature.validate_signature_identity(request(user, keys.primary, "")) ==
             {:ok, user.ap_id}

    assert Signature.validate_signature_identity(request(user, keys.secondary, "")) ==
             {:ok, user.ap_id}
  end

  test "the actor's exact secondary RSA key verifies", keys do
    user = actor(keys)

    assert Signature.validate_signature_identity(request(user, keys.secondary, "#secondary")) ==
             {:ok, user.ap_id}
  end

  test "an undeclared fragment cannot borrow the primary RSA key", keys do
    user = actor(keys)

    assert Signature.validate_signature_identity(request(user, keys.primary, "#undeclared")) ==
             {:error, :invalid_signature}
  end

  test "a secondary key cannot claim the primary key's identifier", keys do
    user = actor(keys)

    assert Signature.validate_signature_identity(request(user, keys.secondary, "#primary")) ==
             {:error, :invalid_signature}
  end

  test "a primary key cannot claim the secondary key's identifier", keys do
    user = actor(keys)

    assert Signature.validate_signature_identity(request(user, keys.primary, "#secondary")) ==
             {:error, :invalid_signature}
  end

  test "a named key owned by a different actor does not authenticate this actor", keys do
    user =
      actor(keys, fn actor_id, methods ->
        [%{hd(methods) | "owner" => actor_id <> "/other"}]
      end)

    assert Signature.validate_signature_identity(request(user, keys.primary, "#primary")) ==
             {:error, :invalid_signature}
  end

  test "a contradictory controller cannot override a named key's owner", keys do
    user =
      actor(keys, fn actor_id, methods ->
        [Map.put(hd(methods), "controller", actor_id <> "/other")]
      end)

    assert Signature.validate_signature_identity(request(user, keys.primary, "#primary")) ==
             {:error, :invalid_signature}
  end

  test "conflicting id and @id spellings cannot grant named-key authority", keys do
    user =
      actor(keys, fn actor_id, methods ->
        [Map.put(hd(methods), "@id", actor_id <> "#different")]
      end)

    assert Signature.validate_signature_identity(request(user, keys.primary, "#primary")) ==
             {:error, :invalid_signature}
  end

  test "an undeclared key cannot be rescued by anonymous historical PEM material", keys do
    user =
      actor(keys, fn _actor_id, methods -> [List.last(methods)] end,
        public_key: keys.secondary.pem,
        public_key_history: [keys.primary.pem]
      )

    assert Signature.validate_signature_identity(request(user, keys.primary, "#undeclared")) ==
             {:error, :invalid_signature}
  end

  test "a legacy cached actor without named key metadata remains usable", keys do
    user = actor(keys, fn _actor_id, _methods -> nil end, public_key: keys.primary.pem)

    assert Signature.validate_signature_identity(request(user, keys.primary, "#main-key")) ==
             {:ok, user.ap_id}
  end

  test "RFC 9421 verifies the exact secondary key", keys do
    user = actor(keys)

    assert Signature.validate_signature_identity(
             message_request(user, keys.secondary, "#secondary")
           ) ==
             {:ok, user.ap_id}
  end

  test "RFC 9421 cannot borrow a different named key", keys do
    user = actor(keys)

    assert Signature.validate_signature_identity(
             message_request(user, keys.secondary, "#primary")
           ) ==
             {:error, :invalid_signature}
  end

  test "RFC 9421 cannot borrow an undeclared key", keys do
    user = actor(keys)

    assert Signature.validate_signature_identity(
             message_request(user, keys.primary, "#undeclared")
           ) ==
             {:error, :invalid_signature}
  end

  test "actor extensions retain named keys without overriding normalized output", keys do
    method = %{
      "id" => "https://keys.example/actor#primary",
      "owner" => "https://keys.example/actor",
      "publicKeyPem" => keys.primary.pem
    }

    extensions =
      ActorExtensions.extract(%{
        "id" => "https://keys.example/actor",
        "type" => "Person",
        "publicKey" => method
      })

    assert extensions["publicKey"] == method

    normalized = %{"id" => "https://keys.example/actor", "publicKey" => %{"id" => "trusted"}}

    assert ActorExtensions.merge_into_actor(normalized, extensions)["publicKey"] == %{
             "id" => "trusted"
           }
  end

  test "remote actor import retains both RSA keys and their names", keys do
    clear_config([:instance, :federating], true)
    actor_id = "https://named-key.example/users/import-#{System.unique_integer([:positive])}"

    methods = [
      %{"id" => actor_id <> "#primary", "owner" => actor_id, "publicKeyPem" => keys.primary.pem},
      %{
        "id" => actor_id <> "#secondary",
        "owner" => actor_id,
        "publicKeyPem" => keys.secondary.pem
      }
    ]

    document = %{
      "@context" => ["https://www.w3.org/ns/activitystreams", "https://w3id.org/security/v1"],
      "id" => actor_id,
      "type" => "Person",
      "preferredUsername" => "imported",
      "inbox" => actor_id <> "/inbox",
      "outbox" => actor_id <> "/outbox",
      "followers" => actor_id <> "/followers",
      "following" => actor_id <> "/following",
      "publicKey" => methods
    }

    Tesla.Mock.mock(fn env ->
      if env.url == actor_id do
        %{
          env
          | status: 200,
            headers: [{"content-type", "application/activity+json"}],
            body: Jason.encode!(document)
        }
      else
        %{env | status: 404, body: ""}
      end
    end)

    assert {:ok, user} = ActivityPub.make_user_from_ap_id(actor_id)
    assert length(User.public_keys(user)) == 2
    assert user.actor_extensions["publicKey"] == methods

    assert Signature.validate_signature_identity(request(user, keys.secondary, "#secondary")) ==
             {:ok, actor_id}
  end

  test "a genuine rotation retains the former key under its actual name", keys do
    user = actor(keys)

    changed =
      rotate(user, keys.secondary.pem, %{
        "publicKey" => %{
          "id" => user.ap_id <> "#primary",
          "owner" => user.ap_id,
          "publicKeyPem" => keys.secondary.pem
        }
      })

    assert [%{"type" => "UnfathomablyNamedSigningKeys"}] =
             Enum.map(changed.public_key_history, &Jason.decode!/1)

    assert Signature.validate_signature_identity(request(changed, keys.primary, "#primary")) ==
             {:ok, user.ap_id}
  end

  test "a key name can rotate without losing in-flight signatures or changing its PEM", keys do
    user = actor(keys)

    changed =
      rotate(user, user.public_key, %{
        "publicKey" => %{
          "id" => user.ap_id <> "#renamed",
          "owner" => user.ap_id,
          "publicKeyPem" => keys.primary.pem
        }
      })

    assert length(changed.public_key_history) == 1

    assert Signature.validate_signature_identity(request(changed, keys.primary, "#primary")) ==
             {:ok, user.ap_id}
  end

  test "named history cannot lend one former key to another former name", keys do
    user = actor(keys)

    changed =
      rotate(user, keys.secondary.pem, %{
        "publicKey" => %{
          "id" => user.ap_id <> "#current",
          "owner" => user.ap_id,
          "publicKeyPem" => keys.secondary.pem
        }
      })

    assert Signature.validate_signature_identity(request(changed, keys.primary, "#secondary")) ==
             {:error, :invalid_signature}
  end

  test "foreign named history cannot authenticate this actor", keys do
    user = actor(keys, fn _actor_id, methods -> [hd(methods)] end, public_key: keys.primary.pem)
    other = user.ap_id <> "/different"

    history =
      Jason.encode!(%{
        "type" => "UnfathomablyNamedSigningKeys",
        "actor" => other,
        "methods" => [
          %{
            "id" => user.ap_id <> "#primary",
            "owner" => other,
            "publicKeyPem" => keys.secondary.pem
          }
        ]
      })

    changed = Pleroma.Repo.update!(Ecto.Changeset.change(user, public_key_history: [history]))
    {:ok, _cached} = User.set_cache(changed)

    assert Signature.validate_signature_identity(request(changed, keys.secondary, "#primary")) ==
             {:error, :invalid_signature}
  end

  test "one named identifier cannot select two contradictory keys", keys do
    user =
      actor(keys, fn _actor_id, methods ->
        [hd(methods), Map.put(List.last(methods), "id", hd(methods)["id"])]
      end)

    assert Signature.validate_signature_identity(request(user, keys.primary, "#primary")) ==
             {:error, :invalid_signature}
  end

  test "keys beyond the actor method budget cannot lend trust", keys do
    user =
      actor(keys, fn actor_id, methods ->
        Enum.map(1..17, fn number ->
          Map.put(hd(methods), "id", actor_id <> "#key#{number}")
        end)
      end)

    assert Signature.validate_signature_identity(request(user, keys.primary, "#key17")) ==
             {:error, :invalid_signature}
  end

  test "existing anonymous history retains a sole declared conventional main key", keys do
    conventional_key = fn actor_id, _methods ->
      [
        %{
          "id" => actor_id <> "#main-key",
          "owner" => actor_id,
          "publicKeyPem" => keys.secondary.pem
        }
      ]
    end

    user =
      actor(keys, conventional_key,
        public_key: keys.secondary.pem,
        public_key_history: [keys.primary.pem]
      )

    assert Signature.validate_signature_identity(request(user, keys.primary, "#main-key")) ==
             {:ok, user.ap_id}
  end

  test "a snac-style trailing description keeps its exact public key", keys do
    user =
      actor(keys, fn _actor_id, methods ->
        [Map.update!(hd(methods), "publicKeyPem", &(&1 <> "\nDescriptive public key text"))]
      end)

    assert Signature.validate_signature_identity(request(user, keys.primary, "#primary")) ==
             {:ok, user.ap_id}
  end

  test "a mixed public and private PEM declaration cannot lend trust", keys do
    private =
      :public_key.pem_encode([
        :public_key.pem_entry_encode(:RSAPrivateKey, keys.primary.private)
      ])

    user =
      actor(keys, fn _actor_id, methods ->
        [Map.update!(hd(methods), "publicKeyPem", &(&1 <> private))]
      end)

    assert Signature.validate_signature_identity(request(user, keys.primary, "#primary")) ==
             {:error, :invalid_signature}
  end

  test "older mixed-method caches recover the missing legacy key name once", _keys do
    clear_config([:instance, :federating], true)
    f = Fixture.start()
    user = Fixture.persist_actor(f, f.rsa)

    methods = [
      %{"id" => f.actor_id <> "#ed", "controller" => f.actor_id, "publicKeyPem" => f.ed25519.pem}
    ]

    cached =
      Pleroma.Repo.update!(
        Ecto.Changeset.change(user,
          actor_extensions: %{"verificationMethod" => methods}
        )
      )

    {:ok, _cached} = User.set_cache(cached)
    Fixture.serve_actor(f, f.rsa)

    conn = Fixture.request(f, f.rsa)
    assert Signature.validate_signature_identity(conn) == {:ok, f.actor_id}
    assert Signature.validate_signature_identity(conn) == {:ok, f.actor_id}
    assert Fixture.actor_fetches(f) == 1
    assert Map.has_key?(User.get_by_ap_id(f.actor_id).actor_extensions, "publicKey")
  end

  test "failed original-key metadata recovery cannot amplify actor fetches", _keys do
    clear_config([:instance, :federating], true)
    f = Fixture.start()
    user = Fixture.persist_actor(f, f.rsa)

    methods = [
      %{"id" => f.actor_id <> "#ed", "controller" => f.actor_id, "publicKeyPem" => f.ed25519.pem}
    ]

    cached =
      Pleroma.Repo.update!(
        Ecto.Changeset.change(user,
          actor_extensions: %{"verificationMethod" => methods}
        )
      )

    {:ok, _cached} = User.set_cache(cached)
    Fixture.fail_actor(f, 503)

    for _attempt <- 1..4 do
      assert {:error, _reason} = Signature.validate_signature_identity(Fixture.request(f, f.rsa))
    end

    assert Fixture.actor_fetches(f) == 1
  end

  defp message_request(user, material, suffix) do
    Fixture.request(
      %{actor_id: user.ap_id, key_id: user.ap_id <> suffix},
      Map.put(material, :family, :rsa)
    )
  end

  defp rotate(user, pem, extensions) do
    changed =
      user
      # Remote actor refreshes carry a profile name; missing names are not
      # treated as unchanged by the complete remote-profile changeset.
      |> User.remote_user_changeset(%{
        name: user.name,
        public_key: pem,
        actor_extensions: extensions
      })
      |> Pleroma.Repo.update!()

    {:ok, _cached} = User.set_cache(changed)
    changed
  end

  defp material do
    {:ok, private_pem} = Keys.generate_rsa_pem()
    {:ok, private, public} = Keys.keys_from_pem(private_pem)
    entry = :public_key.pem_entry_encode(:SubjectPublicKeyInfo, public)
    %{private: private, public: public, pem: :public_key.pem_encode([entry])}
  end

  defp actor(keys, amend_methods \\ fn _actor_id, methods -> methods end, options \\ []) do
    actor_id = "https://named-key.example/actors/#{System.unique_integer([:positive])}"

    methods = [
      %{"id" => actor_id <> "#primary", "owner" => actor_id, "publicKeyPem" => keys.primary.pem},
      %{
        "id" => actor_id <> "#secondary",
        "owner" => actor_id,
        "publicKeyPem" => keys.secondary.pem
      }
    ]

    metadata = %{"id" => actor_id, "type" => "Person"}
    declared = amend_methods.(actor_id, methods)
    metadata = if is_nil(declared), do: metadata, else: Map.put(metadata, "publicKey", declared)

    attributes = [
      ap_id: actor_id,
      local: false,
      name: "Named signing-key actor",
      actor_extensions: Map.drop(metadata, ["id", "type"]),
      public_key: keys.primary.pem <> keys.secondary.pem,
      last_refreshed_at: NaiveDateTime.utc_now()
    ]

    user = insert(:user, Keyword.merge(attributes, options))
    {:ok, _cached} = User.set_cache(user)
    user
  end

  defp request(user, material, suffix) do
    body = Jason.encode!(%{"type" => "Create", "actor" => user.ap_id})

    headers = %{
      "(request-target)" => "post /inbox",
      "host" => "receiver.example",
      "date" => :httpd_util.rfc1123_date() |> to_string(),
      "digest" => "SHA-256=" <> Base.encode64(:crypto.hash(:sha256, body))
    }

    signature = HTTPSignatures.sign(material.private, user.ap_id <> suffix, headers)

    # Host is populated by the server's HTTP parser. New Plug rejects setting
    # it through put_req_header/3, so build the actual parsed request headers.
    Plug.Test.conn(:post, "https://receiver.example/inbox", body)
    |> Map.put(:req_headers, Map.to_list(headers))
    |> put_req_header("signature", signature)
  end
end

# end of signature_named_key_test.exs
