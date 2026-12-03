# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.MRF.MediaProxyWarmingPolicyTest do
  use ExUnit.Case
  use Pleroma.Tests.Helpers

  alias Pleroma.Web.ActivityPub.MRF
  alias Pleroma.Web.ActivityPub.MRF.MediaProxyWarmingPolicy
  alias Pleroma.Workers.MediaProxyWarmingWorker

  import Mock

  @message %{
    "type" => "Create",
    "object" => %{
      "type" => "Note",
      "content" => "content",
      "attachment" => [
        %{"url" => [%{"href" => "http://example.com/image.jpg"}]}
      ]
    }
  }

  @message_with_history %{
    "type" => "Create",
    "object" => %{
      "type" => "Note",
      "content" => "content",
      "formerRepresentations" => %{
        "orderedItems" => [
          %{
            "type" => "Note",
            "content" => "content",
            "attachment" => [
              %{"url" => [%{"href" => "http://example.com/image.jpg"}]}
            ]
          }
        ]
      }
    }
  }

  setup do: clear_config([:media_proxy, :enabled], true)

  test "it queues media warming without fetching inside MRF" do
    with_mock MediaProxyWarmingWorker,
      enqueue: fn url ->
        send(self(), {:queued_url, url})
        {:ok, %Oban.Job{}}
      end do
      assert {:ok, @message} = MediaProxyWarmingPolicy.filter(@message)
      assert_receive {:queued_url, "http://example.com/image.jpg"}
    end
  end

  test "it does nothing when no attachments are present" do
    object =
      @message["object"]
      |> Map.delete("attachment")

    message =
      @message
      |> Map.put("object", object)

    with_mock MediaProxyWarmingWorker, enqueue: fn _ -> {:ok, %Oban.Job{}} end do
      MediaProxyWarmingPolicy.filter(message)
      refute called(MediaProxyWarmingWorker.enqueue(:_))
    end
  end

  test "warms an image but not a nested HTML link attachment" do
    message = %{
      @message
      | "object" => %{
          @message["object"]
          | "attachment" => [
              %{
                "type" => "Document",
                "mediaType" => "image/jpeg",
                "url" => [
                  %{"href" => "http://example.com/image.jpg", "mediaType" => "image/jpeg"}
                ]
              },
              %{
                "type" => "Link",
                "mediaType" => "application/octet-stream",
                "url" => [
                  %{
                    "href" => "https://example.com/products",
                    "mediaType" => "application/octet-stream"
                  }
                ]
              }
            ]
        }
    }

    with_mock MediaProxyWarmingWorker,
      enqueue: fn url ->
        send(self(), {:queued_url, url})
        {:ok, %Oban.Job{}}
      end do
      assert {:ok, ^message} = MediaProxyWarmingPolicy.filter(message)
      assert_receive {:queued_url, "http://example.com/image.jpg"}
      refute_receive {:queued_url, "https://example.com/products"}
    end
  end

  test "does not warm explicitly non-media document URLs" do
    message =
      put_in(@message, ["object", "attachment"], [
        %{
          "type" => "Document",
          "mediaType" => "text/html",
          "url" => [%{"href" => "https://example.com/page"}]
        }
      ])

    with_mock MediaProxyWarmingWorker, enqueue: fn _ -> flunk("HTML page was queued") end do
      assert {:ok, ^message} = MediaProxyWarmingPolicy.filter(message)
    end
  end

  test "warms a single object attachment" do
    message =
      Map.update!(@message, "object", fn object ->
        Map.put(object, "attachment", %{"url" => "http://example.com/image.jpg"})
      end)

    with_mock MediaProxyWarmingWorker,
      enqueue: fn url ->
        send(self(), {:queued_url, url})
        {:ok, %Oban.Job{}}
      end do
      assert {:ok, ^message} = MediaProxyWarmingPolicy.filter(message)
      assert_receive {:queued_url, "http://example.com/image.jpg"}
    end
  end

  test "history-aware" do
    with_mock MediaProxyWarmingWorker, enqueue: fn _ -> {:ok, %Oban.Job{}} end do
      MRF.filter_one(MediaProxyWarmingPolicy, @message_with_history)

      assert called(MediaProxyWarmingWorker.enqueue(:_))
    end
  end

  test "works with Updates" do
    with_mock MediaProxyWarmingWorker, enqueue: fn _ -> {:ok, %Oban.Job{}} end do
      MRF.filter_one(MediaProxyWarmingPolicy, @message_with_history |> Map.put("type", "Update"))

      assert called(MediaProxyWarmingWorker.enqueue(:_))
    end
  end
end

# end of media_proxy_warming_policy_test.exs
