# Unfathomably canonical linked-note publication
# File: bookmark_publication_contract_test.exs
# Purpose: Prove canonical note identity and owning-commit notification ordering.
# Does not create Solid stores, send LDNs or claim nanopublication wire support.

defmodule Pleroma.Web.ActivityPub.BookmarkPublicationContractTest do
  use Pleroma.DataCase

  import Mock
  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Notification
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.MRF
  alias Pleroma.Web.ActivityPub.NativeObject
  alias Pleroma.Web.ActivityPub.SideEffects
  alias Pleroma.Web.Federator

  @target "https://document.example/page#passage"

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :federating], true)
    clear_config([:pipeline, :side_effects], SideEffects)
    clear_config([:pipeline, :federator], Federator)
    clear_config([:pipeline, :mrf], MRF)
    {:ok, user: insert(:user)}
  end

  test "the authored note has its own identity and never adopts a claimed author", %{user: user} do
    input = params() |> Map.put("actor", "https://other.example/actor") |> Map.put("id", @target)
    assert {:ok, activity} = NativeObject.create(user, input)
    object = activity.object.data
    refute object["id"] == @target
    assert object["target"] == @target
    assert object["url"] == @target
    assert object["attributedTo"] == user.ap_id
    assert Object.get_by_ap_id(object["id"]).data["content"] =~ "Independent note"
  end

  test "outgoing ActivityStreams names preserve authored ampersands as plain text", %{
    user: user
  } do
    input = params() |> Map.put("title", "Science & Fiction")

    assert {:ok, activity} = NativeObject.create(user, input)
    assert activity.object.data["name"] == "Science & Fiction"
  end

  test "live effects wait until the canonical linked note is committed", %{user: user} do
    parent = self()

    with_mock SideEffects, [:passthrough],
      handle_after_transaction: fn meta ->
        [object] =
          Repo.all(Object)
          |> Enum.filter(&(&1.data["https://unfathomably.social/ns#family"] == "bookmarks"))

        send(
          parent,
          {:committed_note, Repo.in_transaction?(), object.data["id"], object.data["target"],
           object.data["attributedTo"]}
        )

        meta
      end do
      assert {:ok, activity} =
               Repo.transaction(fn ->
                 assert {:ok, activity} = NativeObject.create(user, params())
                 refute_receive {:committed_note, _, _, _, _}
                 activity
               end)

      assert_receive {:committed_note, false, id, @target, author}
      assert id == activity.object.data["id"]
      assert author == user.ap_id
    end
  end

  test "an outer rollback discards the note and its live effects", %{user: user} do
    parent = self()
    before = counts(user)

    with_mock SideEffects, [:passthrough],
      handle_after_transaction: fn meta ->
        send(parent, :unexpected_note_effect)
        meta
      end do
      assert {:error, :caller_refused} =
               Repo.transaction(fn ->
                 assert {:ok, _activity} = NativeObject.create(user, params())
                 Repo.rollback(:caller_refused)
               end)
    end

    assert counts(user) == before
    refute_receive :unexpected_note_effect
  end

  test "a delivery reservation failure rolls back rows and the reserved SQL job", %{user: user} do
    parent = self()
    before = counts(user)

    with_mocks [
      {Federator, [:passthrough],
       [
         publish: fn activity ->
           %{"activity_id" => activity.data["id"]}
           |> Oban.Job.new(queue: "publisher", worker: "Pleroma.Workers.PublisherWorker")
           |> Repo.insert!()

           {:error, :delivery_reservation_refused}
         end
       ]},
      {SideEffects, [:passthrough],
       [
         handle_after_transaction: fn meta ->
           send(parent, :unexpected_note_effect)
           meta
         end
       ]}
    ] do
      assert {:error, _reason} = NativeObject.create(user, params())
    end

    assert counts(user) == before
    refute_receive :unexpected_note_effect
  end

  defp params do
    %{
      "template" => "bookmarks",
      "title" => "A useful document",
      "content" => "Independent note about a passage.",
      "visibility" => "public",
      "fields" => %{"url" => @target, "site_name" => "Document publisher"}
    }
  end

  defp counts(user) do
    {Repo.aggregate(Activity, :count), Repo.aggregate(Object, :count),
     Repo.aggregate(Notification, :count), Repo.aggregate(Oban.Job, :count),
     Repo.get!(User, user.id).note_count}
  end
end

# end of bookmark_publication_contract_test.exs
