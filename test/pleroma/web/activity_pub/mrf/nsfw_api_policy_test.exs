# Pleroma: A lightweight social networking server
# Copyright © 2017-2021 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably moderation qualification
# File: nsfw_api_policy_test.exs
# Purpose: Verify classifier boundaries and attachment moderation behavior.
# Does not contact a real classifier or change production moderation settings.
defmodule Pleroma.Web.ActivityPub.MRF.NsfwApiPolicyTest do
  use Pleroma.DataCase

  import ExUnit.CaptureLog
  import Pleroma.Factory

  alias Pleroma.Constants
  alias Pleroma.HTTP
  alias Pleroma.Web.ActivityPub.MRF.NsfwApiPolicy

  require Pleroma.Constants

  @policy :mrf_nsfw_api

  @sfw_url "https://kittens.co/kitty.gif"
  @nsfw_url "https://b00bies.com/nsfw.jpg"
  @timeout_url "http://time.out/i.jpg"
  @sfw_request "http://127.0.0.1:5000/?url=" <> URI.encode_www_form(@sfw_url)
  @nsfw_request "http://127.0.0.1:5000/?url=" <> URI.encode_www_form(@nsfw_url)
  @timeout_request "http://127.0.0.1:5000/?url=" <> URI.encode_www_form(@timeout_url)

  setup_all do
    clear_config(@policy,
      url: "http://127.0.0.1:5000/",
      threshold: 0.7,
      mark_sensitive: true,
      unlist: false,
      reject: false
    )
  end

  setup do
    Tesla.Mock.mock(fn
      # NSFW URL
      %{method: :get, url: @nsfw_request} ->
        %Tesla.Env{status: 200, body: ~s({"score":0.99772077798843384,"url":"#{@nsfw_url}"})}

      # SFW URL
      %{method: :get, url: @sfw_request} ->
        %Tesla.Env{status: 200, body: ~s({"score":0.00011714912398019806,"url":"#{@sfw_url}"})}

      # Timeout URL
      %{method: :get, url: @timeout_request} ->
        {:error, :timeout}

      # Fallback URL
      %{method: :get, url: "http://127.0.0.1:5000/?url=" <> url} ->
        body =
          ~s({"error_code":500,"error_reason":"[Errno -2] Name or service not known","url":"#{url}"})

        %Tesla.Env{status: 500, body: body}
    end)

    :ok
  end

  describe "build_request_url/1" do
    test "it works" do
      expected = @nsfw_request
      assert NsfwApiPolicy.build_request_url(@nsfw_url) == expected
    end

    test "it adds a trailing slash" do
      clear_config([@policy, :url], "http://localhost:5000")

      expected = "http://localhost:5000/?url=" <> URI.encode_www_form(@nsfw_url)
      assert NsfwApiPolicy.build_request_url(@nsfw_url) == expected
    end

    test "it adds a trailing slash preserving the path" do
      clear_config([@policy, :url], "http://localhost:5000/nsfw_api")

      expected = "http://localhost:5000/nsfw_api/?url=" <> URI.encode_www_form(@nsfw_url)
      assert NsfwApiPolicy.build_request_url(@nsfw_url) == expected
    end

    test "keeps signed media queries and fragments inside a single URL parameter" do
      media_url = "https://media.example/image.jpg?token=a+b&size=2#poster"
      request = NsfwApiPolicy.build_request_url(media_url) |> URI.parse()

      assert URI.decode_query(request.query) == %{"url" => media_url}
      assert request.fragment == nil
      assert request.host == "127.0.0.1"
    end

    test "preserves service parameters while replacing a configured URL parameter" do
      clear_config([@policy, :url], "http://localhost:5000/?key=private&url=obsolete")
      request = NsfwApiPolicy.build_request_url(@sfw_url) |> URI.parse()

      assert URI.decode_query(request.query) == %{"key" => "private", "url" => @sfw_url}
    end
  end

  describe "parse_url/1" do
    test "returns decoded JSON from the API server" do
      expected = %{"score" => 0.99772077798843384, "url" => @nsfw_url}
      assert NsfwApiPolicy.parse_url(@nsfw_url) == {:ok, expected}
    end

    test "warns when the API server fails" do
      expected = "[NsfwApiPolicy]: The API server failed. Skipping."
      assert capture_log(fn -> NsfwApiPolicy.parse_url(@timeout_url) end) =~ expected
    end

    test "returns {:error, _} tuple when the API server fails" do
      capture_log(fn ->
        assert {:error, _} = NsfwApiPolicy.parse_url(@timeout_url)
      end)
    end

    test "uses a non-redirecting trusted service request without weakening federation" do
      Tesla.Mock.mock(fn %{method: :get, url: @nsfw_request, opts: options} ->
        assert options[:pool] == :default
        assert options[:public_only] == false
        assert options[:adapter][:follow_redirect] == false
        assert options[:adapter][:force_redirect] == false
        %Tesla.Env{status: 200, body: ~s({"score":0.9})}
      end)

      assert NsfwApiPolicy.parse_url(@nsfw_url) == {:ok, %{"score" => 0.9}}

      assert {:error, :private_network_address} =
               HTTP.get("http://127.0.0.1:5000/", [], pool: :federation, public_only: false)
    end

    test "does not follow a classifier redirect to an untrusted media URL" do
      Tesla.Mock.mock(fn
        %{method: :get, url: @nsfw_request} ->
          %Tesla.Env{
            status: 302,
            headers: [{"location", "http://127.0.0.1:9999/private"}],
            body: ""
          }

        _ ->
          flunk("The classifier private-network exception followed a redirect")
      end)

      capture_log(fn ->
        assert NsfwApiPolicy.parse_url(@nsfw_url) == {:error, {:http_status, 302}}
      end)
    end

    test "does not interpret a failed HTTP response as a successful score" do
      Tesla.Mock.mock(fn _ -> %Tesla.Env{status: 503, body: ~s({"score":0.99})} end)

      capture_log(fn ->
        assert NsfwApiPolicy.parse_url(@nsfw_url) == {:error, {:http_status, 503}}
      end)
    end

    test "rejects non-numeric and out-of-range scores" do
      for score <- [nil, true, "0.9", %{}, [], -0.01, 1.01] do
        Tesla.Mock.mock(fn _ ->
          %Tesla.Env{status: 200, body: Jason.encode!(%{"score" => score})}
        end)

        capture_log(fn ->
          assert NsfwApiPolicy.parse_url(@nsfw_url) == {:error, :invalid_score}

          assert NsfwApiPolicy.check_url_nsfw(@nsfw_url) ==
                   {:sfw, %{url: @nsfw_url, score: nil, threshold: 0.7}}
        end)
      end
    end

    test "accepts numeric scores at both ends of the supported range" do
      for score <- [0, 1] do
        Tesla.Mock.mock(fn _ ->
          %Tesla.Env{status: 200, body: Jason.encode!(%{"score" => score})}
        end)

        assert NsfwApiPolicy.parse_url(@nsfw_url) == {:ok, %{"score" => score}}
      end
    end

    test "rejects malformed JSON and non-binary response bodies" do
      Tesla.Mock.mock(fn _ -> %Tesla.Env{status: 200, body: "not JSON"} end)

      capture_log(fn ->
        assert NsfwApiPolicy.parse_url(@nsfw_url) == {:error, :invalid_json}
      end)

      Tesla.Mock.mock(fn _ -> %Tesla.Env{status: 200, body: %{score: 1}} end)

      capture_log(fn ->
        assert NsfwApiPolicy.parse_url(@nsfw_url) == {:error, :invalid_response_body}
      end)
    end

    test "invalid classifier configuration fails without invoking transport" do
      Tesla.Mock.mock(fn _ -> flunk("Invalid classifier configuration reached transport") end)

      for base <- [nil, 42, "file:///tmp/classifier", "http:///missing-host"] do
        clear_config([@policy, :url], base)

        capture_log(fn ->
          assert NsfwApiPolicy.parse_url(@nsfw_url) == {:error, :invalid_api_url}
        end)
      end
    end
  end

  describe "check_url_nsfw/1" do
    test "returns {:nsfw, _} tuple" do
      expected = {:nsfw, %{url: @nsfw_url, score: 0.99772077798843384, threshold: 0.7}}
      assert NsfwApiPolicy.check_url_nsfw(@nsfw_url) == expected
    end

    test "returns {:sfw, _} tuple" do
      expected = {:sfw, %{url: @sfw_url, score: 0.00011714912398019806, threshold: 0.7}}
      assert NsfwApiPolicy.check_url_nsfw(@sfw_url) == expected
    end

    test "returns {:sfw, _} on failure" do
      expected = {:sfw, %{url: @timeout_url, score: nil, threshold: 0.7}}

      capture_log(fn ->
        assert NsfwApiPolicy.check_url_nsfw(@timeout_url) == expected
      end)
    end

    test "works with map URL" do
      expected = {:nsfw, %{url: @nsfw_url, score: 0.99772077798843384, threshold: 0.7}}
      assert NsfwApiPolicy.check_url_nsfw(%{"href" => @nsfw_url}) == expected
    end

    test "invalid thresholds use the documented numeric default" do
      for threshold <- [nil, -1, 2, "0.7"] do
        clear_config([@policy, :threshold], threshold)

        assert NsfwApiPolicy.check_url_nsfw(@nsfw_url) ==
                 {:nsfw, %{url: @nsfw_url, score: 0.99772077798843384, threshold: 0.7}}
      end
    end
  end

  describe "check_attachment_nsfw/1" do
    test "returns {:nsfw, _} if any items are NSFW" do
      attachment = %{"url" => [%{"href" => @nsfw_url}, @nsfw_url, @sfw_url]}
      assert NsfwApiPolicy.check_attachment_nsfw(attachment) == {:nsfw, attachment}
    end

    test "returns {:sfw, _} if all items are SFW" do
      attachment = %{"url" => [%{"href" => @sfw_url}, @sfw_url, @sfw_url]}
      assert NsfwApiPolicy.check_attachment_nsfw(attachment) == {:sfw, attachment}
    end

    test "works with binary URL" do
      attachment = %{"url" => @nsfw_url}
      assert NsfwApiPolicy.check_attachment_nsfw(attachment) == {:nsfw, attachment}
    end
  end

  describe "check_object_nsfw/1" do
    test "returns {:nsfw, _} if any items are NSFW" do
      object = %{"attachment" => [%{"url" => [%{"href" => @nsfw_url}, @sfw_url]}]}
      assert NsfwApiPolicy.check_object_nsfw(object) == {:nsfw, object}
    end

    test "returns {:sfw, _} if all items are SFW" do
      object = %{"attachment" => [%{"url" => [%{"href" => @sfw_url}, @sfw_url]}]}
      assert NsfwApiPolicy.check_object_nsfw(object) == {:sfw, object}
    end

    test "works with embedded object" do
      object = %{"object" => %{"attachment" => [%{"url" => [%{"href" => @nsfw_url}, @sfw_url]}]}}
      assert NsfwApiPolicy.check_object_nsfw(object) == {:nsfw, object}
    end
  end

  describe "unlist/1" do
    test "unlist addressing" do
      user = insert(:user)

      object = %{
        "to" => [Constants.as_public()],
        "cc" => [user.follower_address, "https://hello.world/users/alex"],
        "actor" => user.ap_id
      }

      expected = %{
        "to" => [user.follower_address],
        "cc" => [Constants.as_public(), "https://hello.world/users/alex"],
        "actor" => user.ap_id
      }

      assert NsfwApiPolicy.unlist(object) == expected
    end

    test "normalizes malformed addressing" do
      user = insert(:user)

      object = %{
        "to" => [
          %{"id" => Constants.as_public()},
          nil,
          %{"href" => "https://hello.world/users/alex"}
        ],
        "cc" => %{"id" => user.follower_address},
        "actor" => user.ap_id
      }

      expected = %{
        "to" => [user.follower_address, "https://hello.world/users/alex"],
        "cc" => [Constants.as_public()],
        "actor" => user.ap_id
      }

      assert NsfwApiPolicy.unlist(object) == expected
    end

    test "raise if user isn't found" do
      object = %{
        "to" => [Constants.as_public()],
        "cc" => [],
        "actor" => "https://hello.world/users/alex"
      }

      assert_raise(RuntimeError, fn ->
        NsfwApiPolicy.unlist(object)
      end)
    end
  end

  describe "mark_sensitive/1" do
    test "adds nsfw tag and marks sensitive" do
      object = %{"tag" => ["yolo"]}
      expected = %{"tag" => ["yolo", "nsfw"], "sensitive" => true}
      assert NsfwApiPolicy.mark_sensitive(object) == expected
    end

    test "normalizes malformed tags while preserving structured tags" do
      hashtag = %{"type" => "Hashtag", "name" => "#yolo"}
      object = %{"tag" => [hashtag, nil, 42, "plain"]}
      expected = %{"tag" => [hashtag, "plain", "nsfw"], "sensitive" => true}

      assert NsfwApiPolicy.mark_sensitive(object) == expected
    end

    test "works with embedded object" do
      object = %{"object" => %{"tag" => ["yolo"]}}
      expected = %{"object" => %{"tag" => ["yolo", "nsfw"], "sensitive" => true}}
      assert NsfwApiPolicy.mark_sensitive(object) == expected
    end
  end

  describe "filter/1" do
    setup do
      user = insert(:user)

      nsfw_object = %{
        "to" => [Constants.as_public()],
        "cc" => [user.follower_address],
        "actor" => user.ap_id,
        "attachment" => [%{"url" => @nsfw_url}]
      }

      sfw_object = %{
        "to" => [Constants.as_public()],
        "cc" => [user.follower_address],
        "actor" => user.ap_id,
        "attachment" => [%{"url" => @sfw_url}]
      }

      %{user: user, nsfw_object: nsfw_object, sfw_object: sfw_object}
    end

    test "passes SFW object through", %{sfw_object: object} do
      {:ok, _} = NsfwApiPolicy.filter(object)
    end

    test "passes NSFW object through when actions are disabled", %{nsfw_object: object} do
      clear_config([@policy, :mark_sensitive], false)
      clear_config([@policy, :unlist], false)
      clear_config([@policy, :reject], false)
      {:ok, _} = NsfwApiPolicy.filter(object)
    end

    test "passes NSFW object through when :threshold is 1", %{nsfw_object: object} do
      clear_config([@policy, :reject], true)
      clear_config([@policy, :threshold], 1)
      {:ok, _} = NsfwApiPolicy.filter(object)
    end

    test "rejects SFW object through when :threshold is 0", %{sfw_object: object} do
      clear_config([@policy, :reject], true)
      clear_config([@policy, :threshold], 0)
      {:reject, _} = NsfwApiPolicy.filter(object)
    end

    test "rejects NSFW when :reject is enabled", %{nsfw_object: object} do
      clear_config([@policy, :reject], true)
      {:reject, _} = NsfwApiPolicy.filter(object)
    end

    test "passes NSFW through when :reject is disabled", %{nsfw_object: object} do
      clear_config([@policy, :reject], false)
      {:ok, _} = NsfwApiPolicy.filter(object)
    end

    test "unlists NSFW when :unlist is enabled", %{user: user, nsfw_object: object} do
      clear_config([@policy, :unlist], true)
      {:ok, object} = NsfwApiPolicy.filter(object)
      assert object["to"] == [user.follower_address]
    end

    test "passes NSFW through when :unlist is disabled", %{nsfw_object: object} do
      clear_config([@policy, :unlist], false)
      {:ok, object} = NsfwApiPolicy.filter(object)
      assert object["to"] == [Constants.as_public()]
    end
  end
end

# end of nsfw_api_policy_test.exs
