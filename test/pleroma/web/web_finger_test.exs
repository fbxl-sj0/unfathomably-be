# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably BE
# File: web_finger_test.exs
# Purpose: Cover local discovery and remote WebFinger parsing and identity checks.
# Responsibilities: Exercise discovery documents with isolated HTTP fixtures.
# This file does not contact real peers or deliver federated activities.

defmodule Pleroma.Web.WebFingerTest do
  use Pleroma.DataCase, async: false
  alias Pleroma.Web.ActivityPub.Marketplace
  alias Pleroma.Web.WebFinger
  import ExUnit.CaptureLog
  import Pleroma.Factory
  import Tesla.Mock

  setup do
    request_mock = fn env ->
      # Tesla's HostHeader middleware adds this transport header after the
      # historical fixtures were written. The shared fixture dispatcher
      # matches the protocol headers exactly, so remove only the generated
      # Host header before dispatching the request.
      headers = Enum.reject(env.headers, fn {name, _value} -> name == "host" end)
      apply(HttpRequestMock, :request, [%{env | headers: headers}])
    end

    # WebFinger discovery can cross a task/process boundary. Keep both the
    # current-test mock and its global fallback so this module remains
    # independent when the suite is split across operating-system processes.
    mock_global(request_mock)
    mock(request_mock)
    :ok
  end

  test "advertises supported FEP-3b86 activity intents" do
    clear_config([:instance, :federating], true)

    user = insert(:user)
    endpoint = Pleroma.Web.Endpoint.url()
    follow_template = endpoint <> "/activitypub/externalInteraction?uri={object}"
    create_template = endpoint <> "/share?url={object}"
    links = WebFinger.represent_user(user, "JSON")["links"]

    assert %{"template" => ^follow_template} =
             Enum.find(links, &(&1["rel"] == "https://w3id.org/fep/3b86/Follow"))

    assert %{"template" => ^create_template} =
             Enum.find(links, &(&1["rel"] == "https://w3id.org/fep/3b86/Create"))
  end

  describe "host meta" do
    test "returns a link to the xml lrdd" do
      host_info = WebFinger.host_meta()

      assert String.contains?(host_info, Pleroma.Web.Endpoint.url())
    end
  end

  describe "incoming webfinger request" do
    test "works for fqns" do
      user = insert(:user)

      {:ok, result} =
        WebFinger.webfinger("#{user.nickname}@#{Pleroma.Web.Endpoint.host()}", "XML")

      assert is_binary(result)
    end

    test "works for Unicode local usernames" do
      user = insert(:user, nickname: "書評")

      assert {:ok, result} =
               WebFinger.webfinger(
                 "acct:#{user.nickname}@#{Pleroma.Web.Endpoint.host()}",
                 "JSON"
               )

      username = URI.encode(user.nickname, &URI.char_unreserved?/1)

      assert result["subject"] ==
               "acct:#{username}@#{Pleroma.Web.WebFinger.domain()}"
    end

    test "works for ap_ids" do
      user = insert(:user)

      {:ok, result} = WebFinger.webfinger(user.ap_id, "XML")
      assert is_binary(result)
    end

    test "treats a legacy nil alias list as empty" do
      user = insert(:user, also_known_as: nil)

      assert WebFinger.represent_user(user, "JSON")["aliases"] == [user.ap_id]
    end

    test "resolves the marketplace service actor through its conventional handle" do
      {:ok, actor} = Marketplace.service_actor()

      {:ok, result} =
        WebFinger.webfinger(
          "#{Marketplace.service_actor_webfinger_nickname()}@#{Pleroma.Web.Endpoint.host()}",
          "JSON"
        )

      assert result["subject"] ==
               "acct:#{Marketplace.service_actor_webfinger_nickname()}@#{Pleroma.Web.WebFinger.domain()}"

      assert actor.ap_id in result["aliases"]
    end
  end

  test "requires exact match for Endpoint host or WebFinger domain" do
    clear_config([Pleroma.Web.WebFinger, :domain], "pleroma.dev")
    user = insert(:user)

    assert {:error, "Couldn't find user"} ==
             WebFinger.webfinger("#{user.nickname}@#{Pleroma.Web.Endpoint.host()}xxxx", "JSON")

    assert {:error, "Couldn't find user"} ==
             WebFinger.webfinger("#{user.nickname}@pleroma.devxxxx", "JSON")

    assert {:ok, _} =
             WebFinger.webfinger("#{user.nickname}@#{Pleroma.Web.Endpoint.host()}", "JSON")

    assert {:ok, _} =
             WebFinger.webfinger("#{user.nickname}@pleroma.dev", "JSON")
  end

  describe "fingering" do
    test "returns error for nonsensical input" do
      capture_log(fn ->
        assert {:error, _} = WebFinger.finger("bliblablu")
        assert {:error, _} = WebFinger.finger("pleroma.social")
        assert {:error, _} = WebFinger.finger("https://%")
      end)
    end

    test "returns non-success HTTP statuses as errors without logging response bodies" do
      response_body = "private upstream diagnostic"

      Tesla.Mock.mock(fn
        %{url: "https://webfinger-status.example/.well-known/host-meta"} ->
          {:ok, %Tesla.Env{status: 404, body: ""}}

        %{
          url:
            "https://webfinger-status.example/.well-known/webfinger?resource=acct:alice@webfinger-status.example"
        } ->
          {:ok, %Tesla.Env{status: 503, body: response_body}}
      end)

      logs =
        capture_log(
          [level: :debug],
          fn ->
            assert {:error, {:http_status, 503}} =
                     WebFinger.finger("alice@webfinger-status.example")
          end
        )

      assert logs =~ "HTTP status 503"
      refute logs =~ response_body
    end

    test "handles json documents without a links array" do
      Tesla.Mock.mock(fn
        %{url: "https://nolinks.example/.well-known/host-meta"} ->
          {:ok, %Tesla.Env{status: 404, body: ""}}

        %{
          url:
            "https://nolinks.example/.well-known/webfinger?resource=acct:alice@nolinks.example",
          headers: headers
        } ->
          assert {"accept", "application/jrd+json, application/json, application/xrd+xml;q=0.9"} in headers

          {:ok,
           %Tesla.Env{
             status: 200,
             body: ~s({"subject":"acct:alice@nolinks.example"}),
             headers: [{"content-type", "application/jrd+json"}]
           }}
      end)

      assert {:ok, data} = WebFinger.finger("alice@nolinks.example")
      assert data["subject"] == "acct:alice@nolinks.example"
      refute Map.has_key?(data, "ap_id")
    end

    test "rejects successful WebFinger responses that are not JSON objects" do
      for {host, body} <- [{"array-jrd.example", "[]"}, {"null-jrd.example", "null"}] do
        host_meta_url = "https://#{host}/.well-known/host-meta"
        webfinger_url = "https://#{host}/.well-known/webfinger?resource=acct:alice@#{host}"

        Tesla.Mock.mock(fn
          %{url: ^host_meta_url} ->
            {:ok, %Tesla.Env{status: 404, body: ""}}

          %{url: ^webfinger_url} ->
            {:ok,
             %Tesla.Env{
               status: 200,
               body: body,
               headers: [{"content-type", "application/jrd+json"}]
             }}
        end)

        assert {:error, :invalid_webfinger} = WebFinger.finger("alice@#{host}")
      end
    end

    test "keeps valid discovery links when malformed siblings follow them" do
      ap_id = "https://siblings.example/users/alice"
      template = "https://siblings.example/authorize?acct={uri}"

      for value <- [
            nil,
            false,
            42,
            [],
            %{},
            "",
            "  ",
            "javascript:alert(1)//{uri}",
            "data:text/html,unsafe",
            "//evil.example/authorize?acct={uri}",
            "/authorize?acct={uri}",
            "https:///authorize?acct={uri}",
            "https://user@evil.example/authorize?acct={uri}"
          ],
          media_type <- [
            "application/activity+json",
            ~s(application/ld+json; profile="https://www.w3.org/ns/activitystreams")
          ] do
        body =
          Jason.encode!(%{
            "subject" => "acct:alice@siblings.example",
            "links" => [
              %{"rel" => "self", "type" => "application/activity+json", "href" => ap_id},
              %{"rel" => "http://ostatus.org/schema/1.0/subscribe", "template" => template},
              %{"rel" => "self", "type" => media_type, "href" => value},
              %{"rel" => "http://ostatus.org/schema/1.0/subscribe", "template" => value}
            ]
          })

        Tesla.Mock.mock(fn
          %{url: "https://siblings.example/.well-known/host-meta"} ->
            {:ok, %Tesla.Env{status: 404, body: ""}}

          %{
            url:
              "https://siblings.example/.well-known/webfinger?resource=acct:alice@siblings.example"
          } ->
            {:ok,
             %Tesla.Env{
               status: 200,
               body: body,
               headers: [{"content-type", "application/jrd+json"}]
             }}
        end)

        assert {:ok, data} = WebFinger.finger("alice@siblings.example")
        assert data["ap_id"] == ap_id
        assert data["subscribe_address"] == template
      end
    end

    test "omits unsafe subscribe templates from JSON WebFinger results" do
      domain = "unsafe-subscribe.example"
      host_meta_url = "https://#{domain}/.well-known/host-meta"
      webfinger_url = "https://#{domain}/.well-known/webfinger?resource=acct:alice@#{domain}"

      body =
        Jason.encode!(%{
          "subject" => "acct:alice@#{domain}",
          "links" => [
            %{
              "rel" => "self",
              "type" => "application/activity+json",
              "href" => "https://#{domain}/users/alice"
            },
            %{
              "rel" => "http://ostatus.org/schema/1.0/subscribe",
              "template" => "javascript:alert(1)//{uri}"
            }
          ]
        })

      Tesla.Mock.mock(fn
        %{url: ^host_meta_url} ->
          {:ok, %Tesla.Env{status: 404, body: ""}}

        %{url: ^webfinger_url} ->
          {:ok,
           %Tesla.Env{
             status: 200,
             body: body,
             headers: [{"content-type", "application/jrd+json"}]
           }}
      end)

      assert {:ok, data} = WebFinger.finger("alice@#{domain}")
      refute Map.has_key?(data, "subscribe_address")
    end

    test "omits unsafe subscribe templates from XRD fallback results" do
      domain = "unsafe-xrd.example"
      host_meta_url = "https://#{domain}/.well-known/host-meta"
      webfinger_url = "https://#{domain}/.well-known/webfinger?resource=acct:alice@#{domain}"

      body =
        "<XRD><Subject>acct:alice@#{domain}</Subject>" <>
          "<Link rel=\"http://ostatus.org/schema/1.0/subscribe\" " <>
          "template=\"javascript:alert(1)//{uri}\"/></XRD>"

      Tesla.Mock.mock(fn
        %{url: ^host_meta_url} ->
          {:ok, %Tesla.Env{status: 404, body: ""}}

        %{url: ^webfinger_url} ->
          {:ok,
           %Tesla.Env{
             status: 200,
             body: body,
             headers: [{"content-type", "application/jrd+json"}]
           }}
      end)

      assert {:ok, data} = WebFinger.finger("alice@#{domain}")
      refute Map.has_key?(data, "subscribe_address")
    end

    test "skips malformed self links without inventing an actor identifier" do
      body =
        Jason.encode!(%{
          "subject" => "acct:alice@badlinks.example",
          "links" =>
            Enum.map([nil, false, 42, [], %{}, "", "  "], fn value ->
              %{"rel" => "self", "type" => "application/activity+json", "href" => value}
            end)
        })

      Tesla.Mock.mock(fn
        %{url: "https://badlinks.example/.well-known/host-meta"} ->
          {:ok, %Tesla.Env{status: 404, body: ""}}

        %{
          url:
            "https://badlinks.example/.well-known/webfinger?resource=acct:alice@badlinks.example"
        } ->
          {:ok,
           %Tesla.Env{
             status: 200,
             body: body,
             headers: [{"content-type", "application/jrd+json"}]
           }}
      end)

      assert {:ok, data} = WebFinger.finger("alice@badlinks.example")
      assert data["subject"] == "acct:alice@badlinks.example"
      refute Map.has_key?(data, "ap_id")
    end

    test "rejects malformed remote subjects without raising" do
      for subject <- [
            "acct:alice@",
            "acct:@malformed.example",
            "acct:alice@/wrong",
            "acct:alice@malformed.example:bogus",
            "acct:alice@malformed.example:65536"
          ] do
        Tesla.Mock.mock(fn env ->
          if String.ends_with?(env.url, "/.well-known/host-meta") do
            {:ok, %Tesla.Env{status: 404, body: ""}}
          else
            assert String.starts_with?(
                     env.url,
                     "https://malformed.example/.well-known/webfinger?"
                   )

            {:ok,
             %Tesla.Env{
               status: 200,
               body: Jason.encode!(%{"subject" => subject}),
               headers: [{"content-type", "application/jrd+json"}]
             }}
          end
        end)

        assert {:error, {:webfinger_invalid, _request_url, %{"subject" => ^subject}}} =
                 WebFinger.finger("alice@malformed.example")
      end
    end

    test "rejects non-object JSON resource descriptors without raising" do
      for body <- ["null", "[]", "42", ~s("resource")] do
        Tesla.Mock.mock(fn
          %{url: "https://nonobject.example/.well-known/host-meta"} ->
            {:ok, %Tesla.Env{status: 404, body: ""}}

          %{
            url:
              "https://nonobject.example/.well-known/webfinger?resource=acct:alice@nonobject.example"
          } ->
            {:ok,
             %Tesla.Env{
               status: 200,
               body: body,
               headers: [{"content-type", "application/jrd+json"}]
             }}
        end)

        assert {:error, :invalid_webfinger} =
                 WebFinger.finger("alice@nonobject.example")
      end
    end

    test "accepts an XRD answer mislabeled as JSON by a cache" do
      Tesla.Mock.mock(fn
        %{url: "https://xrd-cache.example/.well-known/host-meta"} ->
          {:ok, %Tesla.Env{status: 404, body: ""}}

        %{
          url:
            "https://xrd-cache.example/.well-known/webfinger?resource=acct:alice@xrd-cache.example"
        } ->
          {:ok,
           %Tesla.Env{
             status: 200,
             headers: [{"content-type", "application/jrd+json"}],
             body:
               ~s(<?xml version="1.0"?><XRD xmlns="http://docs.oasis-open.org/ns/xri/xrd-1.0"><Subject>acct:alice@xrd-cache.example</Subject><Link rel="self" type="application/activity+json" href="https://xrd-cache.example/users/alice"/></XRD>)
           }}
      end)

      assert {:ok, data} = WebFinger.finger("alice@xrd-cache.example")
      assert data["subject"] == "acct:alice@xrd-cache.example"
      assert data["ap_id"] == "https://xrd-cache.example/users/alice"
    end

    test "accepts an ActivityStreams-profiled self link in XRD" do
      Tesla.Mock.mock(fn
        %{url: "https://xrd-ld.example/.well-known/host-meta"} ->
          {:ok, %Tesla.Env{status: 404, body: ""}}

        %{
          url: "https://xrd-ld.example/.well-known/webfinger?resource=acct:alice@xrd-ld.example"
        } ->
          {:ok,
           %Tesla.Env{
             status: 200,
             headers: [{"content-type", "application/xrd+xml"}],
             body:
               ~s(<?xml version="1.0"?><XRD xmlns="http://docs.oasis-open.org/ns/xri/xrd-1.0">) <>
                 ~s(<Subject>acct:alice@xrd-ld.example</Subject>) <>
                 ~s(<Link rel="self" type='application/ld+json; profile="https://www.w3.org/ns/activitystreams"' href="https://xrd-ld.example/users/alice"/>) <>
                 ~s(</XRD>)
           }}
      end)

      assert {:ok, data} = WebFinger.finger("alice@xrd-ld.example")
      assert data["ap_id"] == "https://xrd-ld.example/users/alice"
    end

    test "returns error when there is no content-type header" do
      Tesla.Mock.mock(fn
        %{url: "https://social.heldscal.la/.well-known/host-meta"} ->
          {:ok,
           %Tesla.Env{
             status: 200,
             body: File.read!("test/fixtures/tesla_mock/social.heldscal.la_host_meta")
           }}

        %{
          url:
            "https://social.heldscal.la/.well-known/webfinger?resource=acct:invalid_content@social.heldscal.la"
        } ->
          {:ok, %Tesla.Env{status: 200, body: ""}}
      end)

      user = "invalid_content@social.heldscal.la"
      assert {:error, {:content_type, nil}} = WebFinger.finger(user)
    end

    test "returns error when fails parse xml or json" do
      user = "invalid_content@social.heldscal.la"
      assert {:error, %Jason.DecodeError{}} = WebFinger.finger(user)
    end

    test "returns the ActivityPub actor URI for an ActivityPub user" do
      user = "framasoft@framatube.org"

      {:ok, _data} = WebFinger.finger(user)
    end

    test "it work for AP-only user" do
      user = "kpherox@mstdn.jp"

      {:ok, data} = WebFinger.finger(user)

      assert data["magic_key"] == nil
      assert data["salmon"] == nil

      assert data["topic"] == nil
      assert data["subject"] == "acct:kPherox@mstdn.jp"
      assert data["ap_id"] == "https://mstdn.jp/users/kPherox"
      assert data["subscribe_address"] == "https://mstdn.jp/authorize_interaction?acct={uri}"
    end

    test "it gets the xrd endpoint" do
      {:ok, template} = WebFinger.find_lrdd_template("social.heldscal.la")

      assert template == "https://social.heldscal.la/.well-known/webfinger?resource={uri}"
    end

    test "it gets the xrd endpoint for hubzilla" do
      {:ok, template} = WebFinger.find_lrdd_template("macgirvin.com")

      assert template == "https://macgirvin.com/xrd/?uri={uri}"
    end

    test "it gets the xrd endpoint for statusnet" do
      {:ok, template} = WebFinger.find_lrdd_template("status.alpicola.com")

      assert template == "https://status.alpicola.com/main/xrd?uri={uri}"
    end

    test "it works with idna domains as nickname" do
      nickname = "lain@" <> to_string(:idna.encode("zetsubou.みんな"))

      {:ok, _data} = WebFinger.finger(nickname)
    end

    test "it works with idna domains as link" do
      ap_id = "https://" <> to_string(:idna.encode("zetsubou.みんな")) <> "/users/lain"
      {:ok, _data} = WebFinger.finger(ap_id)
    end

    test "preserves bracketed IPv6 hosts and non-default ports from actor URLs" do
      actor_id = "https://[2606:4700:4700::1111]:8443/users/alice"
      expected_authority = "https://[2606:4700:4700::1111]:8443/"

      Tesla.Mock.mock(fn env ->
        assert String.starts_with?(env.url, expected_authority)

        if String.ends_with?(env.url, "/.well-known/host-meta") do
          {:ok, %Tesla.Env{status: 404, body: ""}}
        else
          assert {"accept", "application/jrd+json, application/json, application/xrd+xml;q=0.9"} in env.headers

          {:ok,
           %Tesla.Env{
             status: 200,
             body:
               Jason.encode!(%{
                 "subject" => "acct:alice@[2606:4700:4700::1111]:8443",
                 "links" => [
                   %{
                     "rel" => "self",
                     "type" => "application/activity+json",
                     "href" => actor_id
                   }
                 ]
               }),
             headers: [{"content-type", "application/jrd+json"}]
           }}
        end
      end)

      assert {:ok, %{"ap_id" => ^actor_id}} = WebFinger.finger(actor_id)
    end

    test "delegated verification consumes the original WebFinger deadline" do
      owner = self()
      actor_id = "https://origin-deadline.example/users/alice"

      response = %Tesla.Env{
        status: 200,
        body:
          Jason.encode!(%{
            "subject" => "acct:alice@handle-deadline.example",
            "links" => [
              %{"rel" => "self", "type" => "application/activity+json", "href" => actor_id}
            ]
          }),
        headers: [{"content-type", "application/jrd+json"}]
      }

      Tesla.Mock.mock(fn %{url: url} ->
        uri = URI.parse(url)

        if uri.path == "/.well-known/host-meta" do
          {:ok, %Tesla.Env{status: 404}}
        else
          send(owner, {:webfinger_request, uri.host})
          # Both responses fit a fresh 800 ms limit. Their combined latency
          # exceeds one lookup budget even if the follow-up starts immediately.
          Process.sleep(500)
          {:ok, response}
        end
      end)

      log =
        capture_log(fn ->
          assert {:error, :timeout} = WebFinger.finger("alice@origin-deadline.example", 800)
        end)

      assert log =~ "WebFinger lookup timed out"
      assert log =~ "timeout_ms: 800"
      assert_received {:webfinger_request, "origin-deadline.example"}
      assert_received {:webfinger_request, "handle-deadline.example"}
    end

    test "respects json content-type" do
      Tesla.Mock.mock(fn
        %{
          url:
            "https://mastodon.social/.well-known/webfinger?resource=acct:emelie@mastodon.social"
        } ->
          {:ok,
           %Tesla.Env{
             status: 200,
             body: File.read!("test/fixtures/tesla_mock/webfinger_emelie.json"),
             headers: [{"content-type", "application/jrd+json"}]
           }}

        %{url: "https://mastodon.social/.well-known/host-meta"} ->
          {:ok,
           %Tesla.Env{
             status: 200,
             body: File.read!("test/fixtures/tesla_mock/mastodon.social_host_meta")
           }}
      end)

      {:ok, _data} = WebFinger.finger("emelie@mastodon.social")
    end

    test "respects xml content-type" do
      Tesla.Mock.mock(fn
        %{
          url: "https://pawoo.net/.well-known/webfinger?resource=acct:pekorino@pawoo.net"
        } ->
          {:ok,
           %Tesla.Env{
             status: 200,
             body: File.read!("test/fixtures/tesla_mock/https___pawoo.net_users_pekorino.xml"),
             headers: [{"content-type", "application/xrd+xml"}]
           }}

        %{url: "https://pawoo.net/.well-known/host-meta"} ->
          {:ok,
           %Tesla.Env{
             status: 200,
             body: File.read!("test/fixtures/tesla_mock/pawoo.net_host_meta")
           }}
      end)

      {:ok, _data} = WebFinger.finger("pekorino@pawoo.net")
    end

    test "refuses to process XML remote entities" do
      Tesla.Mock.mock(fn
        %{
          url: "https://pawoo.net/.well-known/webfinger?resource=acct:pekorino@pawoo.net"
        } ->
          {:ok,
           %Tesla.Env{
             status: 200,
             body: File.read!("test/fixtures/xml_external_entities.xml"),
             headers: [{"content-type", "application/xrd+xml"}]
           }}

        %{url: "https://pawoo.net/.well-known/host-meta"} ->
          {:ok,
           %Tesla.Env{
             status: 200,
             body: File.read!("test/fixtures/tesla_mock/pawoo.net_host_meta")
           }}
      end)

      capture_log(fn ->
        assert :error = WebFinger.finger("pekorino@pawoo.net")
      end)
    end

    test "prevents spoofing" do
      Tesla.Mock.mock(fn
        %{
          url: "https://gleasonator.com/.well-known/webfinger?resource=acct:alex@gleasonator.com"
        } ->
          {:ok,
           %Tesla.Env{
             status: 200,
             body: File.read!("test/fixtures/tesla_mock/webfinger_spoof.json"),
             headers: [{"content-type", "application/jrd+json"}]
           }}

        %{url: "https://gleasonator.com/.well-known/host-meta"} ->
          {:ok,
           %Tesla.Env{
             status: 200,
             body: File.read!("test/fixtures/tesla_mock/gleasonator.com_host_meta")
           }}
      end)

      {:error, _data} = WebFinger.finger("alex@gleasonator.com")
    end
  end
end

# end of web_finger_test.exs
