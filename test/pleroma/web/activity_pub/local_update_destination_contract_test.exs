# Unfathomably BE: local_update_destination_contract_test.exs
# Prove local group/project edit boundaries without freezing normal mentions.
# Does not publish production content or change remote-origin edit policy.

defmodule Pleroma.Web.ActivityPub.LocalUpdateDestinationContractTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Activity
  alias Pleroma.NativeVisibilityContractFixture, as: Fixture
  alias Pleroma.Object
  alias Pleroma.Object.Updater
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.ActivityPubController
  alias Pleroma.Web.ActivityPub.GroupUpdateFanout
  alias Pleroma.Web.ActivityPub.ObjectValidators.UpdateValidator
  alias Pleroma.Web.ActivityPub.Utils
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.MastodonAPI.StatusView

  import Mock
  import Pleroma.Factory

  @public "https://www.w3.org/ns/activitystreams#Public"

  setup do
    clear_config([:instance, :federating], false)
    clear_config([Pleroma.Nostr, :enabled], false)
    clear_config([Pleroma.ATProto, :enabled], false)
    clear_config([Pleroma.Diaspora, :enabled], false)
    :ok
  end

  for field <- ["to", "cc"] do
    test "object #{field} cannot add another Group destination" do
      owner = insert(:user)
      group = insert(:user, actor_type: "Group")
      data = fixture_update(owner, %{unquote(field) => [@public, group.ap_id]})
      refute UpdateValidator.cast_and_validate(data, local: true).valid?
    end
  end

  for field <- ["to", "cc", "audience"] do
    test "envelope #{field} cannot add another Group destination" do
      owner = insert(:user)
      group = insert(:user, actor_type: "Group")
      data = fixture_update(owner) |> Map.put(unquote(field), [group.ap_id])
      refute UpdateValidator.cast_and_validate(data, local: true).valid?
    end
  end

  test "a Group target is also a publication destination" do
    owner = insert(:user)
    group = insert(:user, actor_type: "Group")
    data = fixture_update(owner, %{"target" => group.ap_id})
    refute UpdateValidator.cast_and_validate(data, local: true).valid?
  end

  for field <- ~w[context target partOf repository project] do
    test "Ticket #{field} cannot move an issue to an uncached repository" do
      owner = insert(:user)
      original = %{"type" => "Ticket", unquote(field) => "https://forge.example/projects/one"}

      data =
        fixture_update(owner, %{unquote(field) => "https://forge.example/projects/two"}, original)

      refute UpdateValidator.cast_and_validate(data, local: true).valid?
    end
  end

  test "an embedded reference to the same project remains valid" do
    owner = insert(:user)
    target = "https://forge.example/projects/one"

    data =
      fixture_update(owner, %{"context" => %{"id" => target}}, %{
        "type" => "Ticket",
        "context" => target
      })

    assert UpdateValidator.cast_and_validate(data, local: true).valid?
  end

  test "existing Groups survive duplicate and embedded recipient spellings" do
    owner = insert(:user)
    group = insert(:user, actor_type: "Group")

    data =
      fixture_update(owner, %{"cc" => [%{"id" => group.ap_id}, group.ap_id]}, %{
        "cc" => [group.ap_id]
      })

    assert UpdateValidator.cast_and_validate(data, local: true).valid?
  end

  test "a new known Person remains an ordinary mention recipient" do
    owner = insert(:user)
    person = insert(:user)
    data = fixture_update(owner, %{"cc" => [person.ap_id]}) |> Map.put("cc", [person.ap_id])
    assert UpdateValidator.cast_and_validate(data, local: true).valid?
  end

  test "unresolved personal delivery addresses do not require network resolution" do
    owner = insert(:user)
    data = fixture_update(owner, %{"cc" => ["https://unknown.example/reader"]})
    assert UpdateValidator.cast_and_validate(data, local: true).valid?
  end

  test "linking to a Group does not make a content edit a group move" do
    owner = insert(:user)
    group = insert(:user, actor_type: "Group")

    data =
      fixture_update(owner, %{
        "content" => ~s|A reference to <a href="#{group.ap_id}">a group</a>|
      })

    assert UpdateValidator.cast_and_validate(data, local: true).valid?
  end

  test "a new content link cannot fan an Update out through another Group" do
    owner = insert(:user)
    group = insert(:user, actor_type: "Group")
    data = fixture_update(owner, %{"content" => ~s|<a href="#{group.ap_id}">reference</a>|})
    activity = %Activity{actor: owner.ap_id, local: true, recipients: [@public], data: data}

    with_mock GroupUpdateFanout,
      fan_out: fn addressed, _activity ->
        send(self(), {:fanout, addressed.id})
        :ok
      end do
      assert :ok = Utils.maybe_handle_group_updates(activity)
      refute_received {:fanout, _}
    end
  end

  test "an existing explicit Group still receives its Update" do
    owner = insert(:user)
    group = insert(:user, actor_type: "Group")
    data = fixture_update(owner, %{}, %{"audience" => group.ap_id, "cc" => [group.ap_id]})
    activity = %Activity{actor: owner.ap_id, local: true, recipients: [@public], data: data}

    with_mock GroupUpdateFanout,
      fan_out: fn addressed, _activity ->
        send(self(), {:fanout, addressed.id})
        :ok
      end do
      assert :ok = Utils.maybe_handle_group_updates(activity)
      assert_received {:fanout, id}
      assert id == group.id
      refute_received {:fanout, _}
    end
  end

  @tag :destination_compatibility
  test "public audience withdrawal stays valid and narrows the stored projection" do
    owner = insert(:user)
    recipient = insert(:user)

    data =
      fixture_update(owner, %{
        "to" => [recipient.ap_id],
        "cc" => [],
        "updated" => "2026-10-15T12:00:00Z"
      })

    assert UpdateValidator.cast_and_validate(data, local: true).valid?
    original = Object.get_by_ap_id(data["object"]["id"])
    result = Updater.make_new_object_data_from_update_object(original.data, data["object"])
    assert result.updated_data["to"] == [recipient.ap_id]
    assert result.updated_data["cc"] == []
  end

  test "a denied C2S Group move leaves SQL and queued effects unchanged" do
    owner = insert(:user)
    group = insert(:user, actor_type: "Group")
    post = Fixture.note(owner, :public)
    object = Object.get_by_ap_id(post.data["object"])
    data = message(owner, Map.put(object.data, "cc", [group.ap_id]))
    before = {Repo.aggregate(Activity, :count, :id), Repo.aggregate(Oban.Job, :count, :id)}

    conn =
      ActivityPubController.update_outbox(
        Fixture.conn(owner, StatusView),
        Map.put(data, "nickname", owner.nickname)
      )

    assert conn.status == 400

    assert {Repo.aggregate(Activity, :count, :id), Repo.aggregate(Oban.Job, :count, :id)} ==
             before

    assert Object.get_by_ap_id(object.data["id"]).data == object.data
  end

  test "partial edits inherit an existing Group rather than losing it" do
    owner = insert(:user)
    group = insert(:user, actor_type: "Group")
    data = fixture_update(owner, %{}, %{"audience" => group.ap_id})
    data = Map.put(data, "object", %{"id" => data["object"]["id"], "content" => "edited"})
    assert UpdateValidator.cast_and_validate(data, local: true).valid?
  end

  test "remote owned Updates retain their existing destination policy" do
    owner = insert(:user, local: false)
    group = insert(:user, actor_type: "Group")
    data = fixture_update(owner, %{"cc" => [group.ap_id]})
    assert UpdateValidator.cast_and_validate(data, local: false).valid?
  end

  @tag :destination_compatibility
  test "ordinary CommonAPI edits can still add a Person mention" do
    owner = insert(:user)
    person = insert(:user)
    assert {:ok, post} = CommonAPI.post(owner, %{status: "before"})
    # Persist an older source timestamp so both the validator and locked updater
    # see a strictly newer edit without relying on a wall-clock sleep.
    object = Object.normalize(post)

    original_data =
      object.data |> Map.put("published", "2020-01-01T00:00:00Z") |> Map.delete("updated")

    assert {:ok, original} =
             object |> Object.change(%{data: original_data}) |> Object.update_and_set_cache()

    post = %{post | object: original}
    assert {:ok, update} = CommonAPI.update(owner, post, %{status: "after @#{person.nickname}"})
    object = Object.get_by_ap_id(post.data["object"])
    assert object.data["content"] == update.data["object"]["content"]
    # Mention links belong to formatted content; the wire layer constructs
    # ActivityPub Mention tags separately from the stored hashtag list.
    assert object.data["content"]
           |> Floki.parse_fragment!()
           |> Floki.find("a.mention")
           |> Floki.attribute("href") == [person.ap_id]

    assert object.data["source"]["content"] == "after @#{person.nickname}"
  end

  defp fixture_update(owner, changes \\ %{}, original \\ %{}) do
    data =
      Map.merge(
        %{
          "id" => Utils.generate_object_id(),
          "type" => "Note",
          "actor" => owner.ap_id,
          "attributedTo" => owner.ap_id,
          "to" => [@public],
          "cc" => [],
          "content" => "Destination fixture"
        },
        original
      )

    object = Repo.insert!(%Object{data: data})
    message(owner, Map.merge(object.data, changes))
  end

  defp message(owner, object) do
    %{
      "id" => Utils.generate_activity_id(),
      "type" => "Update",
      "actor" => owner.ap_id,
      "to" => [@public],
      "cc" => [],
      "object" => object
    }
  end
end

# end of local_update_destination_contract_test.exs
