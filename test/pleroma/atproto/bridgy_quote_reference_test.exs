# Project: Unfathomably AT Protocol interoperability
# File: bridgy_quote_reference_test.exs
# Purpose: Keep optional native quote references useful without losing posts.
# Responsibilities: Scalar IRIs, alias precedence and quote Link references.
# Does not contact Bridgy, public AppViews or production federation workers.

defmodule Pleroma.ATProto.BridgyQuoteReferenceTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.ATProto.Bridge
  alias Pleroma.ATProto.BridgyCompat
  alias Pleroma.ATProto.Store
  alias Pleroma.EctoType.ActivityPub.ObjectValidators.ObjectID
  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.ObjectValidators.CommonFixes

  import Mock
  import Pleroma.Factory, only: [insert: 1]

  @uri "at://did:plc:s6j27rxb3ic2rxw73ixgqv2p/app.bsky.feed.post/3lexample"
  @missing_uri @uri <> "-missing"
  @quote_rel "https://misskey-hub.net/ns#_misskey_quote"

  setup do
    clear_config([Pleroma.ATProto, :bridge_hosts], ["bsky.brid.gy"])
    clear_config([Pleroma.ATProto, :enabled], false)

    activity = insert(:note_activity)
    object = Object.normalize(activity, fetch: false)
    {:ok, record} = Store.put(%{"uri" => @uri, "cid" => "bafyreiquotetest"}, "explicit")
    assert {:ok, :claimed} = Store.claim_activity(record.uri, activity.id, object.data["id"])
    {:ok, object: object, activity: activity}
  end

  for key <- ["quoteUrl", "quoteUri", "quoteURL", "_misskey_quote"],
      shape <- [:string, "@id", "@value", "id"] do
    test "maps #{key} #{shape} quote references to native objects", %{object: object} do
      key = unquote(key)
      quote = reference(unquote(shape), @uri)
      data = create(%{key => quote})

      assert {:fallback, rewritten} = BridgyCompat.handle_incoming(data, &{:fallback, &1})
      normalized = CommonFixes.fix_quote_url(rewritten["object"])
      assert normalized["quoteUrl"] == object.data["id"]
      assert normalized["content"] == data["object"]["content"]
    end
  end

  for key <- ["quoteUrl", "quoteUri", "quoteURL", "_misskey_quote"] do
    test "an unavailable #{key} quote never rejects the enclosing post" do
      for shape <- [:string, "@id", "@value", "id"] do
        data = create(%{unquote(key) => reference(shape, @missing_uri)})

        assert {:fallback, rewritten} = BridgyCompat.handle_incoming(data, &{:fallback, &1})
        normalized = CommonFixes.fix_quote_url(rewritten["object"])
        refute Map.has_key?(normalized, "quoteUrl")
        assert normalized["content"] == data["object"]["content"]
      end
    end
  end

  for shape <- [:string, "@id", "@value"] do
    test "maps #{shape} FEP-e232 quote Link targets", %{object: object} do
      data = create(%{"tag" => [quote_tag(reference(unquote(shape), @uri))]})

      assert {:fallback, rewritten} = BridgyCompat.handle_incoming(data, &{:fallback, &1})
      assert CommonFixes.fix_quote_url(rewritten["object"])["quoteUrl"] == object.data["id"]
    end
  end

  test "unavailable quote Link targets preserve the post and unrelated tags" do
    mention = %{"type" => "Mention", "href" => "https://remote.example/users/bob"}
    data = create(%{"tag" => [quote_tag(@missing_uri), mention]})

    assert {:fallback, rewritten} = BridgyCompat.handle_incoming(data, &{:fallback, &1})
    assert mention in rewritten["object"]["tag"]
    normalized = CommonFixes.fix_quote_url(rewritten["object"])
    refute Map.has_key?(normalized, "quoteUrl")
    assert normalized["content"] == data["object"]["content"]
  end

  test "canonical quote references do not resolve shadowed aliases or tags" do
    clear_config([Pleroma.ATProto, :enabled], true)
    canonical = "https://remote.example/objects/canonical-quote"

    with_mock Bridge, [:passthrough],
      resolve_reference: fn _uri -> flunk("shadowed quote fetched") end do
      data =
        create(%{
          "quoteUrl" => canonical,
          "quoteUri" => @missing_uri,
          "quoteURL" => @missing_uri,
          "_misskey_quote" => @missing_uri,
          "tag" => [quote_tag(@missing_uri)]
        })

      assert {:fallback, rewritten} = BridgyCompat.handle_incoming(data, &{:fallback, &1})
      assert CommonFixes.fix_quote_url(rewritten["object"])["quoteUrl"] == canonical
    end
  end

  test "explicit quote withdrawals do not resolve older aliases or tags" do
    clear_config([Pleroma.ATProto, :enabled], true)

    with_mock Bridge, [:passthrough],
      resolve_reference: fn _uri -> flunk("withdrawn quote fetched") end do
      data =
        create(%{
          "quoteUrl" => nil,
          "quoteUri" => @missing_uri,
          "quoteURL" => @missing_uri,
          "_misskey_quote" => @missing_uri,
          "tag" => [quote_tag(@missing_uri)]
        })

      assert {:fallback, rewritten} = BridgyCompat.handle_incoming(data, &{:fallback, &1})
      assert Map.has_key?(rewritten["object"], "quoteUrl")
      assert CommonFixes.fix_quote_url(rewritten["object"])["quoteUrl"] == nil
    end
  end

  test "transient optional quote resolution failures do not reject a post" do
    clear_config([Pleroma.ATProto, :enabled], true)

    with_mock Bridge, [:passthrough], resolve_reference: fn _uri -> {:error, :timeout} end do
      data = create(%{"quoteUrl" => @missing_uri})
      assert {:fallback, rewritten} = BridgyCompat.handle_incoming(data, &{:fallback, &1})
      assert_called(Bridge.resolve_reference(@missing_uri))
      refute Map.has_key?(CommonFixes.fix_quote_url(rewritten["object"]), "quoteUrl")
      assert rewritten["object"]["content"] == data["object"]["content"]
    end
  end

  test "malformed optional scalar references preserve post content" do
    values = [
      42,
      %{},
      %{"@id" => %{"@value" => @uri}},
      "_:",
      "at://invalid",
      "at://" <> String.duplicate("x", 3_000)
    ]

    for key <- ["quoteUrl", "quoteUri", "quoteURL", "_misskey_quote"], value <- values do
      data = create(%{key => value})
      assert {:fallback, rewritten} = BridgyCompat.handle_incoming(data, &{:fallback, &1})
      normalized = CommonFixes.fix_quote_url(rewritten["object"])
      refute Map.has_key?(normalized, "quoteUrl")
      assert normalized["content"] == data["object"]["content"]
    end
  end

  test "unavailable mandatory reply references are not silently discarded" do
    data = create(%{"inReplyTo" => @missing_uri})

    assert {:error, :native_atproto_disabled} =
             BridgyCompat.handle_incoming(data, fn _data -> flunk("missing reply accepted") end)
  end

  test "Update objects reconcile scalar quote references", %{object: object} do
    data = %{"quoteUrl" => %{"@value" => @uri}} |> create() |> Map.put("type", "Update")

    assert {:fallback, rewritten} = BridgyCompat.handle_incoming(data, &{:fallback, &1})
    assert CommonFixes.fix_quote_url(rewritten["object"])["quoteUrl"] == object.data["id"]
  end

  test "unavailable Update quotes are not synthesized as withdrawals" do
    data = %{"quoteUrl" => @missing_uri} |> create() |> Map.put("type", "Update")

    assert {:fallback, rewritten} = BridgyCompat.handle_incoming(data, &{:fallback, &1})
    assert rewritten["object"]["quoteUrl"] == @missing_uri
    refute Map.has_key?(CommonFixes.fix_quote_url(rewritten["object"]), "quoteUrl")
  end

  test "HTTP JSON-LD quote scalar behavior is preserved" do
    quote = "https://remote.example/objects/http-quote"

    for shape <- [:string, "@id", "@value", "id"] do
      data = create(%{"quoteUrl" => reference(shape, quote)})
      assert {:fallback, rewritten} = BridgyCompat.handle_incoming(data, &{:fallback, &1})
      assert CommonFixes.fix_quote_url(rewritten["object"])["quoteUrl"] == quote
    end
  end

  test "SDK-percent-encoded native quote references retain canonical record identity", %{
    object: object
  } do
    encoded = "at://" <> URI.encode_www_form(String.replace_prefix(@uri, "at://", ""))

    for key <- ["quoteUrl", "quoteUri", "quoteURL", "_misskey_quote"],
        shape <- [:string, "@id", "@value", "id"] do
      data = create(%{key => reference(shape, encoded)})
      assert {:fallback, rewritten} = BridgyCompat.handle_incoming(data, &{:fallback, &1})
      assert CommonFixes.fix_quote_url(rewritten["object"])["quoteUrl"] == object.data["id"]
    end

    assert BridgyCompat.canonical_uri(encoded) == nil
    assert ObjectID.cast(encoded) == :error
  end

  test "BookWyrm passages are not rewritten into native quote references" do
    data =
      create(%{
        "id" => "https://books.example/user/alice/quotation/123",
        "type" => "Quotation",
        "quote" => @uri
      })

    assert {:fallback, rewritten} = BridgyCompat.handle_incoming(data, &{:fallback, &1})
    assert rewritten["object"]["quote"] == @uri
    refute Map.has_key?(CommonFixes.fix_quote_url(rewritten["object"]), "quoteUrl")
  end

  test "the generic ObjectID boundary remains HTTP-only" do
    assert :error == ObjectID.cast(@uri)
  end

  test "disabled native fetching does not bypass its gate for cached objects" do
    assert BridgyCompat.fetch_native_object(@uri) == {:error, :native_atproto_disabled}
  end

  test "enabled native fetching reuses cached objects without network lookup", %{object: object} do
    clear_config([Pleroma.ATProto, :enabled], true)

    with_mock Bridge, [:passthrough],
      resolve_reference: fn _uri -> flunk("cached object fetched") end do
      assert {:ok, ^object} = BridgyCompat.fetch_native_object(@uri)
    end
  end

  test "uncached native fetching uses the independently resolved projection", %{
    object: object,
    activity: activity
  } do
    clear_config([Pleroma.ATProto, :enabled], true)

    with_mock Bridge, [:passthrough], resolve_reference: fn @missing_uri -> {:ok, activity} end do
      assert {:ok, ^object} = BridgyCompat.fetch_native_object(@missing_uri)
      assert_called(Bridge.resolve_reference(@missing_uri))
    end
  end

  test "invalid and double-encoded optional native references never trigger lookup" do
    clear_config([Pleroma.ATProto, :enabled], true)
    encoded = URI.encode_www_form(String.replace_prefix(@uri, "at://", ""))

    with_mock Bridge, [:passthrough],
      resolve_reference: fn _uri -> flunk("invalid quote fetched") end do
      for reference <- [
            "at://" <> URI.encode_www_form(encoded),
            "at://%FF",
            "at://did%3Aplc%3Aabc%2Fapp.bsky.feed.post%2F.."
          ] do
        data = create(%{"quoteUrl" => reference})
        assert {:fallback, rewritten} = BridgyCompat.handle_incoming(data, &{:fallback, &1})
        refute Map.has_key?(CommonFixes.fix_quote_url(rewritten["object"]), "quoteUrl")
      end
    end
  end

  defp reference(:string, uri), do: uri
  defp reference(key, uri), do: %{key => uri}

  defp quote_tag(href) do
    %{
      "type" => "Link",
      "rel" => ["alternate", @quote_rel],
      "mediaType" => "application/activity+json",
      "href" => href
    }
  end

  defp create(fields) do
    %{
      "id" => "https://remote.example/activities/native-quote",
      "type" => "Create",
      "actor" => "https://remote.example/users/alice",
      "object" =>
        Map.merge(
          %{
            "id" => "https://remote.example/objects/native-quote",
            "type" => "Note",
            "content" => "This post must survive optional quote metadata."
          },
          fields
        )
    }
  end
end

# end of bridgy_quote_reference_test.exs
