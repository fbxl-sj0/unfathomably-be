# Unfathomably MRF: force_mention_flags_test.exs
# Verify independent optional mention flags using cached parent and quote objects.
# Owns tag-policy regressions, not delivery recipients or remote object fetching.
defmodule Pleroma.Web.ActivityPub.MRF.ForceMentionFlagsTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Config
  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.MRF.ForceMention
  alias Pleroma.Web.CommonAPI

  setup do
    clear_config([:mrf, :policies], [])
    clear_config([:mrf_force_mention], [])
    parent_author = insert(:user)
    quote_author = insert(:user)
    {:ok, parent} = CommonAPI.post(parent_author, %{status: "parent"})
    {:ok, quoted} = CommonAPI.post(quote_author, %{status: "quoted"})

    activity = %{
      "type" => "Create",
      "object" => %{
        "type" => "Note",
        "tag" => [],
        "inReplyTo" => Object.normalize(parent).data["id"],
        "quoteUrl" => Object.normalize(quoted).data["id"]
      }
    }

    %{activity: activity, parent_author: parent_author, quote_author: quote_author}
  end

  for {name, parent, quoted} <- [
        {"both disabled", false, false},
        {"only parent enabled", true, false},
        {"only quote enabled", false, true},
        {"both enabled", true, true}
      ] do
    test name, context do
      Config.put([:mrf_force_mention, :mention_parent], unquote(parent))
      Config.put([:mrf_force_mention, :mention_quoted], unquote(quoted))
      assert {:ok, filtered} = ForceMention.filter(context.activity)
      assert mentioned?(filtered, context.parent_author.ap_id) == unquote(parent)
      assert mentioned?(filtered, context.quote_author.ap_id) == unquote(quoted)
    end
  end

  test "missing switches retain the enabled-policy defaults", context do
    assert {:ok, filtered} = ForceMention.filter(context.activity)
    assert mentioned?(filtered, context.parent_author.ap_id)
    assert mentioned?(filtered, context.quote_author.ap_id)
  end

  test "an existing explicit mention is neither removed nor duplicated", context do
    Config.put([:mrf_force_mention, :mention_parent], false)
    Config.put([:mrf_force_mention, :mention_quoted], false)

    tag = %{
      "type" => "Mention",
      "href" => context.parent_author.ap_id,
      "name" => "@" <> context.parent_author.nickname
    }

    activity = put_in(context.activity, ["object", "tag"], [tag, tag])
    assert {:ok, filtered} = ForceMention.filter(activity)
    assert filtered["object"]["tag"] == [tag]
  end

  test "uncached references do not become invented mentions", context do
    activity =
      context.activity
      |> put_in(["object", "inReplyTo"], "https://unresolved.invalid/parent")
      |> put_in(["object", "quoteUrl"], "https://unresolved.invalid/quote")

    assert {:ok, filtered} = ForceMention.filter(activity)
    assert filtered["object"]["tag"] == []
  end

  test "other activity types remain unchanged", context do
    activity = Map.put(context.activity, "type", "Update")
    assert {:ok, ^activity} = ForceMention.filter(activity)
  end

  defp mentioned?(activity, actor) do
    Enum.any?(activity["object"]["tag"], fn tag ->
      tag["type"] == "Mention" and tag["href"] == actor
    end)
  end
end

# end of force_mention_flags_test.exs
