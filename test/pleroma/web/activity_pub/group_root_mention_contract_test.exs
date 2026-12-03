# Project: Unfathomably forum federation
# File: group_root_mention_contract_test.exs
# Purpose: Preserve explicit forum-root addressing without synthetic reply mentions.
# Responsibilities: Exercise wire tags, recipient boundaries and API presentation.
# This file does not grant posting permission or contact external forums.

defmodule Pleroma.Web.ActivityPub.GroupRootMentionContractTest do
  use Pleroma.DataCase, async: true

  require Pleroma.Constants

  import Pleroma.Factory

  alias Pleroma.Web.ActivityPub.Transmogrifier
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.MastodonAPI.StatusView

  setup do
    group = insert(:user, actor_type: "Group", local: false)
    %{group: group}
  end

  defp root(group, fields \\ %{}) do
    Map.merge(
      %{
        "type" => "Page",
        "to" => [Pleroma.Constants.as_public(), group.ap_id],
        "cc" => [],
        "audience" => group.ap_id,
        "tag" => []
      },
      fields
    )
  end

  defp group_mentions(object, group) do
    object
    |> Transmogrifier.add_mention_tags()
    |> Map.fetch!("tag")
    |> Enum.filter(&match?(%{"type" => "Mention", "href" => href} when href == group.ap_id, &1))
  end

  test "explicitly addressed opening posts carry one canonical Group Mention", %{group: group} do
    for type <- ["Note", "Page", "Article"] do
      assert [%{"href" => href, "name" => name}] =
               group_mentions(root(group, %{"type" => type}), group)

      assert href == group.ap_id
      assert name == "@#{group.nickname}"
    end
  end

  test "audience membership alone never promotes a cc-only Group", %{group: group} do
    object = root(group, %{"to" => [Pleroma.Constants.as_public()], "cc" => [group.ap_id]})
    assert group_mentions(object, group) == []
  end

  test "direct delivery without explicit Group audience is not a forum-root mention", %{
    group: group
  } do
    assert group_mentions(Map.delete(root(group), "audience"), group) == []
  end

  test "group replies retain implicit-mention suppression", %{group: group} do
    assert group_mentions(
             root(group, %{"inReplyTo" => "https://example.test/posts/parent"}),
             group
           ) == []
  end

  test "a stale existing Group tag is replaced, not duplicated", %{group: group} do
    tag = %{"type" => "Mention", "href" => group.ap_id, "name" => "@old-name"}
    assert [%{"name" => name}] = group_mentions(root(group, %{"tag" => [tag]}), group)
    assert name == "@#{group.nickname}"
  end

  test "recipient and audience references tolerate bounded wire shapes", %{group: group} do
    assert [_] =
             group_mentions(
               root(group, %{
                 "to" => %{"id" => group.ap_id},
                 "audience" => [%{"id" => group.ap_id}]
               }),
               group
             )

    assert group_mentions(root(group, %{"audience" => %{"unexpected" => true}}), group) == []
  end

  test "wire Group mentions do not become human-visible API mentions", %{group: group} do
    author = insert(:user)

    assert {:ok, activity} =
             CommonAPI.post(author, %{status: "An ordinary forum opening", group_id: group.ap_id})

    assert {:ok, outgoing} = Transmogrifier.prepare_outgoing(activity.data)

    assert Enum.any?(
             outgoing["object"]["tag"],
             &(&1["type"] == "Mention" and &1["href"] == group.ap_id)
           )

    assert StatusView.render("show.json", activity: activity, for: author).mentions == []
  end
end

# end of group_root_mention_contract_test.exs
