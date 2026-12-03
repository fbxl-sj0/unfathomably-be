# Unfathomably BE
# ----------------
#
# File: test/pleroma/atproto/backlinks_test.exs
#
# Purpose:
#   Verify bounded reply-reference parsing and parent validation for ATProto
#   backlink discovery.
#
# Responsibilities:
#   - reject malformed or oversized index pages
#   - retain only validated post-record references
#   - prove a candidate thread directly replies to the requested parent
#
# This file intentionally does NOT make network requests or test the external
# index's availability.

defmodule Pleroma.ATProto.BacklinksTest do
  use ExUnit.Case, async: true

  alias Pleroma.ATProto.Backlinks
  alias Pleroma.ATProto.Client

  @parent_uri "at://did:plc:57vlzz2egy6eqr4nksacmbht/app.bsky.feed.post/3lg2pgq3gq22r"
  @reply_did "did:plc:vc7f4oafdgxsihk4cry2xpze"
  @reply_rkey "3lgwdn7vd722r"
  @reply_uri "at://#{@reply_did}/app.bsky.feed.post/#{@reply_rkey}"

  describe "reply_uris/2" do
    test "keeps only validated post records and removes duplicates" do
      records = [
        %{"did" => @reply_did, "collection" => "app.bsky.feed.post", "rkey" => @reply_rkey},
        %{"did" => @reply_did, "collection" => "app.bsky.feed.post", "rkey" => @reply_rkey},
        %{"did" => @reply_did, "collection" => "app.bsky.feed.like", "rkey" => "like-record"},
        %{"did" => "not-a-did", "collection" => "app.bsky.feed.post", "rkey" => "bad"}
      ]

      assert {:ok, [@reply_uri]} = Backlinks.reply_uris(@parent_uri, %{"records" => records})
    end

    test "limits accepted candidate replies per lookup" do
      records =
        for index <- 1..11 do
          %{
            "did" => @reply_did,
            "collection" => "app.bsky.feed.post",
            "rkey" => "reply-#{index}"
          }
        end

      assert {:ok, uris} = Backlinks.reply_uris(@parent_uri, %{"records" => records})
      assert length(uris) == 10
    end

    test "rejects invalid targets and oversized pages" do
      assert {:error, :invalid_backlink_response} =
               Backlinks.reply_uris("https://example.test/post", %{"records" => []})

      assert {:error, :backlink_page_too_large} =
               Backlinks.reply_uris(@parent_uri, %{"records" => List.duplicate(%{}, 101)})
    end
  end

  describe "valid_reply_thread?/3" do
    test "accepts only the requested post with the exact direct parent" do
      response = %{
        "thread" => %{
          "post" => %{
            "uri" => @reply_uri,
            "record" => %{
              "reply" => %{"parent" => %{"uri" => @parent_uri}}
            }
          }
        }
      }

      assert Backlinks.valid_reply_thread?(response, @reply_uri, @parent_uri)
      refute Backlinks.valid_reply_thread?(response, @reply_uri, @reply_uri)
      refute Backlinks.valid_reply_thread?(response, @parent_uri, @parent_uri)
    end
  end

  test "client uses the identified, bounded backlink endpoint" do
    Tesla.Mock.mock(fn env ->
      uri = URI.parse(env.url)

      assert uri.host == "constellation.microcosm.blue"
      assert uri.path == "/xrpc/blue.microcosm.links.getBacklinks"

      assert Map.new(env.query) == %{
               "subject" => @parent_uri,
               "source" => "app.bsky.feed.post:reply.parent.uri",
               "limit" => 100,
               "reverse" => true
             }

      assert Enum.any?(env.headers, fn {name, value} ->
               String.downcase(name) == "user-agent" and
                 String.starts_with?(value, "Unfathomably-BE")
             end)

      %Tesla.Env{status: 200, body: Jason.encode!(%{"records" => []})}
    end)

    assert {:ok, %{"records" => []}} =
             Client.get_backlinks(
               @parent_uri,
               "app.bsky.feed.post:reply.parent.uri",
               nil,
               500,
               true
             )
  end

  test "rejects an invalid request through the default-argument arity" do
    assert {:error, :invalid_backlink_request} =
             Client.get_backlinks("", "app.bsky.feed.post:reply.parent.uri")
  end
end

# end of test/pleroma/atproto/backlinks_test.exs
