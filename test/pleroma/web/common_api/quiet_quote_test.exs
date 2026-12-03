# Unfathomably quoting: quiet_quote_test.exs
# Check explicit mentions separately from quote attribution and optional MRF policy.
# Uses isolated local fixtures; does not publish to production or remote peers.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.CommonAPI.QuietQuoteTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.Addressing
  alias Pleroma.Web.ActivityPub.MRF.ForceMention
  alias Pleroma.Web.ActivityPub.Transmogrifier
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.CommonAPI.ActivityDraft
  alias Pleroma.Web.MastodonAPI.StatusView

  setup do
    clear_config([:mrf, :policies], [])
    author = insert(:user)
    reader = insert(:user)
    {:ok, parent} = CommonAPI.post(author, %{status: "quoted post"})
    %{author: author, reader: reader, parent: parent}
  end

  test "an author can quote their own public post through the normal composer path", context do
    assert {:ok, quote} =
             CommonAPI.post(context.author, %{
               status: "A follow-up to my earlier post",
               quote_id: context.parent.id
             })

    assert Object.normalize(quote).data["quoteUrl"] == Object.normalize(context.parent).data["id"]
  end

  test "a quote's delivery recipient does not become an explicit human mention", context do
    assert {:ok, draft} =
             ActivityDraft.create(context.reader, %{
               status: "comment",
               quote_id: context.parent.id
             })

    # Draft mentions also carry delivery recipients. Human-visible Mention
    # tags are finalized later, so the draft field is not itself a tag oracle.
    assert context.author.ap_id in draft.mentions
    refute mentioned?(draft.object, context.author.ap_id)
  end

  test "normal publishing keeps a quiet quote quiet without ForceMention", context do
    assert {:ok, quote} =
             CommonAPI.post(context.reader, %{status: "comment", quote_id: context.parent.id})

    object = Object.normalize(quote)

    refute mentioned?(
             Transmogrifier.prepare_object(object.data),
             context.author.ap_id
           )

    assert object.data["quoteUrl"] == Object.normalize(context.parent).data["id"]
  end

  test "an intentional textual mention still tags the quoted author", context do
    assert {:ok, draft} =
             ActivityDraft.create(context.reader, %{
               status: "@#{context.author.nickname} comment",
               quote_id: context.parent.id
             })

    assert context.author.ap_id in draft.mentions

    assert {:ok, quote} =
             CommonAPI.post(context.reader, %{
               status: "@#{context.author.nickname} comment",
               quote_id: context.parent.id
             })

    assert mentioned?(
             Transmogrifier.prepare_object(Object.normalize(quote).data),
             context.author.ap_id
           )
  end

  test "the optional ForceMention policy can still add the quoted author", context do
    clear_config([:mrf_force_mention, :mention_parent], false)
    clear_config([:mrf_force_mention, :mention_quoted], true)

    assert {:ok, draft} =
             ActivityDraft.create(context.reader, %{
               status: "comment",
               quote_id: context.parent.id
             })

    activity = %{"type" => "Create", "object" => Map.put(draft.object, "tag", [])}
    assert {:ok, filtered} = ForceMention.filter(activity)
    assert mentioned?(filtered["object"], context.author.ap_id)
  end

  test "disabling the optional quoted mention does not add a tag", context do
    clear_config([:mrf_force_mention, :mention_parent], false)
    clear_config([:mrf_force_mention, :mention_quoted], false)

    assert {:ok, draft} =
             ActivityDraft.create(context.reader, %{
               status: "comment",
               quote_id: context.parent.id
             })

    activity = %{"type" => "Create", "object" => Map.put(draft.object, "tag", [])}
    assert {:ok, filtered} = ForceMention.filter(activity)
    refute mentioned?(filtered["object"], context.author.ap_id)
  end

  test "both API mention filters keep quote delivery separate from mentions", context do
    {:ok, quote} =
      CommonAPI.post(context.reader, %{status: "comment", quote_id: context.parent.id})

    object = Object.normalize(quote).data
    users = %{context.author.ap_id => context.author}
    assert context.author.ap_id in object["to"]

    assert [] ==
             Addressing.filter_implicit_mention_ap_ids(
               [context.author.ap_id],
               object
             )

    assert [] ==
             Addressing.filter_implicit_mention_ap_ids(
               [context.author.ap_id],
               object,
               users
             )

    rendered =
      StatusView.render("show.json", %{
        activity: quote,
        for: context.reader
      })

    refute Enum.any?(rendered.mentions, &(&1.id == context.author.id))
  end

  test "checks a reply's group context once for the whole recipient list", context do
    recipients = insert_list(4, :user)
    recipient_ids = Enum.map(recipients, & &1.ap_id)
    unknown_address = "https://remote.example/users/unresolved"

    object = %{
      "inReplyTo" => Object.normalize(context.parent).data["id"],
      "cc" => [unknown_address],
      "to" => recipient_ids
    }

    reference = make_ref()
    event = (Repo.config()[:telemetry_prefix] || [:pleroma, :repo]) ++ [:query]

    :ok =
      :telemetry.attach(
        reference,
        event,
        &__MODULE__.observe_address_query/4,
        {self(), reference, unknown_address}
      )

    try do
      assert Addressing.filter_implicit_mention_ap_ids(recipient_ids, object) == recipient_ids
      assert_receive {:address_query, ^reference}
      refute_receive {:address_query, ^reference}, 0
    after
      :telemetry.detach(reference)
    end
  end

  def observe_address_query(_event, _measurements, metadata, {owner, reference, address}) do
    if self() == owner and metadata.params == [address],
      do: send(owner, {:address_query, reference})
  end

  test "ForceMention tags remain visible without duplicate generated tags", context do
    clear_config([:mrf_force_mention, :mention_parent], false)
    clear_config([:mrf_force_mention, :mention_quoted], true)

    {:ok, draft} =
      ActivityDraft.create(context.reader, %{status: "comment", quote_id: context.parent.id})

    assert {:ok, filtered} = ForceMention.filter(%{"type" => "Create", "object" => draft.object})
    outgoing = Transmogrifier.prepare_object(filtered["object"])

    assert Enum.count(
             outgoing["tag"],
             &(&1["type"] == "Mention" and &1["href"] == context.author.ap_id)
           ) == 1
  end

  test "a plain author profile link is not an intentional mention", context do
    {:ok, draft} =
      ActivityDraft.create(context.reader, %{status: "comment", quote_id: context.parent.id})

    object =
      Map.put(draft.object, "content", "<a href=\"#{context.author.ap_id}\">quoted author</a>")

    outgoing = Transmogrifier.prepare_object(object)
    refute mentioned?(outgoing, context.author.ap_id)
  end

  defp mentioned?(object, actor) do
    Enum.any?(object["tag"] || [], &(&1["type"] == "Mention" and &1["href"] == actor))
  end
end

# end of quiet_quote_test.exs
