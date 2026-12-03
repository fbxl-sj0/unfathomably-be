# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: signature_retry_worker_test.exs
# Purpose: cover inbox authentication recovery and canonical document hand-off.
# Responsibilities: exercise signer failures, origin checks and retry outcomes.
# This file does not send live federation requests or publish test activities.

defmodule Pleroma.Workers.SignatureRetryWorkerTest do
  use Pleroma.DataCase, async: false

  import Mock

  alias Pleroma.Instances
  alias Pleroma.Object.Fetcher
  alias Pleroma.Signature
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ForwardedActivityVerifier
  alias Pleroma.Web.Federator
  alias Pleroma.Web.Plugs.EnsureHostMatchesPlug
  alias Pleroma.Web.Plugs.MappedSignatureToIdentityPlug
  alias Pleroma.Workers.SignatureRetryWorker
  alias Plug.Conn

  @actor "https://remote.example/users/alice"

  test "preserves retryable actor fetch failures and cancels terminal ones" do
    terminal_statuses = [400, 404, 405, 406, 501]
    expired = {:tls_alert, {:certificate_expired, ~c"peer certificate expired"}}
    bad_certificate = {:tls_alert, {:bad_certificate, ~c"peer hostname mismatch"}}
    tls_internal_error = {:tls_alert, {:internal_error, ~c"temporary upstream error"}}

    outcomes =
      Enum.map(terminal_statuses, &{:cancel, {:http, &1}}) ++
        [
          {:cancel, {:content_type, "text/html"}},
          {:cancel, expired},
          {:cancel, bad_certificate},
          {:error, tls_internal_error},
          {:error, :timeout},
          {:error, :unresolvable_address},
          {:error, {:http, 503}}
        ]

    Enum.each(outcomes, fn {_, reason} = expected ->
      with_mocks([
        {Signature, [],
         [
           get_actor_id: fn _conn -> {:ok, @actor} end,
           refetch_public_key: fn _conn -> {:ok, "public key"} end,
           validate_signature: fn _conn -> true end
         ]},
        {EnsureHostMatchesPlug, [],
         [
           call: fn conn, [] ->
             Conn.assign(conn, :valid_host_header, true)
           end
         ]},
        {User, [], [get_or_fetch_by_ap_id: fn @actor -> {:error, reason} end]}
      ]) do
        assert SignatureRetryWorker.perform(retry_job(1)) == expected
      end
    end)
  end

  test "retries only transient signer actor lookup failures" do
    for reason <- [:timeout, {:error, :econnrefused}, {:http, 429}, {:http, 503}] do
      with_mock(Signature, get_actor_id: fn _conn -> {:error, reason} end) do
        assert {:error, {:signature_actor, {:error, ^reason}}} =
                 SignatureRetryWorker.perform(retry_job(503))
      end
    end

    for reason <- [:invalid_key_id, {:http, 403}, {:http, 404}] do
      with_mock(Signature, get_actor_id: fn _conn -> {:error, reason} end) do
        assert {:cancel, :invalid_signature} = SignatureRetryWorker.perform(retry_job(403))
      end
    end
  end

  test "cancels jobs that are missing the preserved request metadata" do
    assert {:cancel, :missing_signature_retry_metadata} =
             SignatureRetryWorker.perform(%Oban.Job{
               args: %{"op" => "incoming_failed_signature_ap_doc"}
             })
  end

  test "accepts the same signature actor with an explicit default HTTP port" do
    payload_actor = "http://xwiki.example:80/users/alice"
    signature_actor = "http://xwiki.example/users/alice"

    params = %{
      "id" => "http://xwiki.example:80/activities/accept-1",
      "type" => "Accept",
      "actor" => payload_actor,
      "object" => "https://local.example/activities/follow-1"
    }

    with_mocks([
      {Signature, [],
       [
         get_actor_id: fn _conn -> {:ok, signature_actor} end,
         refetch_public_key: fn _conn -> {:ok, "public key"} end,
         validate_signature: fn _conn -> true end
       ]},
      {EnsureHostMatchesPlug, [],
       [
         call: fn conn, [] ->
           Conn.assign(conn, :valid_host_header, true)
         end
       ]},
      {MappedSignatureToIdentityPlug, [], [call: fn conn, [] -> conn end]},
      {User, [], [get_or_fetch_by_ap_id: fn ^payload_actor -> {:ok, %User{}} end]},
      {Federator, [], [perform: fn :incoming_ap_doc, ^params -> {:ok, :accepted} end]},
      {Instances, [], [reachable?: fn ^payload_actor -> true end]}
    ]) do
      assert {:ok, :accepted} = SignatureRetryWorker.perform(retry_job(params))
    end
  end

  test "accepts a harmless forwarded View after authenticating its transport" do
    signature_actor = "https://forwarder.example/users/bob"

    params = %{
      "id" => @actor <> "/activities/view-1",
      "type" => "View",
      "actor" => @actor,
      "object" => "https://example.test/objects/1"
    }

    with_mocks([
      {Signature, [],
       [
         get_actor_id: fn _conn -> {:ok, signature_actor} end,
         refetch_public_key: fn _conn -> {:ok, "public key"} end,
         validate_signature: fn _conn -> true end
       ]},
      {EnsureHostMatchesPlug, [],
       [
         call: fn conn, [] ->
           Conn.assign(conn, :valid_host_header, true)
         end
       ]},
      {User, [], [get_or_fetch_by_ap_id: fn @actor -> {:ok, %User{}} end]},
      {Federator, [], [perform: fn :incoming_ap_doc, ^params -> {:ok, :ignored} end]},
      {Instances, [], [reachable?: fn @actor -> true end]}
    ]) do
      assert {:ok, :ignored} = SignatureRetryWorker.perform(retry_job(params))
    end
  end

  test "processes canonical origin content rather than the forwarded request body" do
    public = "https://www.w3.org/ns/activitystreams#Public"
    signature_actor = "https://forwarder.example/users/bob"
    activity_id = @actor <> "/activities/create-1"

    canonical = %{
      "id" => activity_id,
      "type" => "Create",
      "actor" => @actor,
      "to" => [@actor <> "/followers"],
      "cc" => [public],
      "object" => %{
        "id" => @actor <> "/statuses/1",
        "type" => "Note",
        "attributedTo" => @actor,
        "to" => [@actor <> "/followers"],
        "cc" => [public],
        "content" => "Origin-authenticated content"
      }
    }

    forwarded =
      canonical
      |> Map.put("to", ["https://untrusted.example/users/target"])
      |> put_in(["object", "content"], "Untrusted forwarded content")
      |> Map.put("signature", %{
        "type" => "RsaSignature2017",
        "creator" => @actor <> "#main-key",
        "created" => DateTime.utc_now() |> DateTime.add(-60, :second) |> DateTime.to_iso8601(),
        "signatureValue" => Base.encode64(:crypto.strong_rand_bytes(256))
      })

    with_mocks([
      {Signature, [],
       [
         get_actor_id: fn _ -> {:ok, signature_actor} end,
         refetch_public_key: fn _ -> {:ok, "public key"} end,
         validate_signature: fn _ -> true end
       ]},
      {EnsureHostMatchesPlug, [],
       [call: fn conn, [] -> Conn.assign(conn, :valid_host_header, true) end]},
      {Fetcher, [],
       [fetch_and_contain_remote_object_from_id: fn ^activity_id -> {:ok, canonical} end]},
      {User, [], [get_or_fetch_by_ap_id: fn @actor -> {:ok, %User{}} end]},
      {Federator, [],
       [perform: fn :incoming_ap_doc, ^canonical -> {:ok, :canonical_processed} end]},
      {Instances, [], [reachable?: fn @actor -> true end]}
    ]) do
      assert {:ok, :canonical_processed} = SignatureRetryWorker.perform(retry_job(forwarded))
    end
  end

  test "retains the actual forwarded activity rejection without weakening authentication" do
    for reason <- [
          :invalid_forwarded_activity,
          :invalid_legacy_signature,
          :invalid_integrity_proof,
          :non_public_activity,
          :origin_mismatch
        ] do
      with_mocks([
        {Signature, [],
         [
           get_actor_id: fn _ -> {:ok, "https://forwarder.example/users/bob"} end,
           refetch_public_key: fn _ -> {:ok, "public key"} end,
           validate_signature: fn _ -> true end
         ]},
        {EnsureHostMatchesPlug, [],
         [call: fn conn, [] -> Conn.assign(conn, :valid_host_header, true) end]},
        {ForwardedActivityVerifier, [], [verify_and_fetch: fn _, _ -> {:error, reason} end]}
      ]) do
        log =
          ExUnit.CaptureLog.capture_log([level: :info], fn ->
            assert {:cancel, ^reason} = SignatureRetryWorker.perform(retry_job(1))
          end)

        assert log =~ "reason=#{inspect(reason)}"
        assert log =~ "category=:forwarded_activity_rejected"
      end
    end
  end

  test "snoozes a cryptographically verified future-dated signature" do
    with_mock(Signature,
      get_actor_id: fn _conn -> {:ok, @actor} end,
      refetch_public_key: fn _conn -> {:ok, "public key"} end,
      validate_signature: fn _conn -> false end,
      future_valid_signature_delay: fn _conn -> {:ok, 42} end
    ) do
      assert {:snooze, 42} = SignatureRetryWorker.perform(retry_job(1))
    end
  end

  test "cancels a future-dated request that does not verify" do
    with_mock(Signature,
      get_actor_id: fn _conn -> {:ok, @actor} end,
      refetch_public_key: fn _conn -> {:ok, "public key"} end,
      validate_signature: fn _conn -> false end,
      future_valid_signature_delay: fn _conn -> :error end
    ) do
      assert {:cancel, :invalid_signature} = SignatureRetryWorker.perform(retry_job(1))
    end
  end

  defp retry_job(status) when is_integer(status) do
    retry_job(%{
      "id" => "https://remote.example/activities/#{status}",
      "type" => "Create",
      "actor" => @actor
    })
  end

  defp retry_job(params) when is_map(params) do
    %Oban.Job{
      args: %{
        "op" => "incoming_failed_signature_ap_doc",
        "method" => "POST",
        "params" => params,
        "req_headers" => [{"host", "example.test"}],
        "request_path" => "/inbox",
        "query_string" => ""
      }
    }
  end
end

# end of signature_retry_worker_test.exs
