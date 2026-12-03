# Unfathomably publication withdrawal regression
# File: announce_withdrawal_test.exs
# Purpose: refuse public self-boost fanout after its source becomes private.
# Uses isolated SQL and mocked fanout, never a production inbox.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.AnnounceWithdrawalTest do
  use Pleroma.DataCase

  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.Federator
  alias Pleroma.Workers.PublisherWorker

  import Mock
  import Pleroma.Factory

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :federating], true)
    :ok
  end

  test "public self-boost must not embed a subsequent private edit" do
    source = insert(:note_activity)
    object = Object.normalize(source, fetch: false)
    assert object.data["actor"] == source.actor
    envelope = insert(:note_activity)

    data =
      envelope.data
      |> Map.put("type", "Announce")
      |> Map.put("actor", source.actor)
      |> Map.put("object", object.data["id"])

    assert {:ok, announce} =
             envelope
             |> Ecto.Changeset.change(actor: source.actor, data: data)
             |> Repo.update()

    assert {:ok, job} = Federator.publish(announce)

    private =
      object.data
      |> Map.put("content", "private replacement content")
      |> Map.put("to", [User.get_by_ap_id(source.actor).follower_address])
      |> Map.put("cc", [])

    assert {:ok, _} = object |> Ecto.Changeset.change(data: private) |> Repo.update()
    assert {:ok, _} = Cachex.clear(:object_cache)
    assert Pleroma.Web.ActivityPub.Visibility.is_private?(%Object{data: private})

    with_mock Federator, [:passthrough],
      perform: fn :publish, _current, _opts -> flunk("withdrawn boost reached fanout") end do
      assert {:cancel, :public_visibility_withdrawn} = PublisherWorker.perform(job)
    end
  end

  test "serialized public boost is checked again before inbox delivery" do
    source = insert(:note_activity)
    object = Object.normalize(source, fetch: false)
    data = source.data |> Map.put("type", "Announce") |> Map.put("object", object.data)
    private = object.data |> Map.put("to", [source.actor]) |> Map.put("cc", [])
    assert {:ok, _} = object |> Ecto.Changeset.change(data: private) |> Repo.update()

    job = %Oban.Job{
      args: %{
        "op" => "publish_one",
        "module" => "Elixir.Pleroma.Web.ActivityPub.Publisher",
        "params" => %{"id" => data["id"], "json" => Jason.encode!(data)}
      }
    }

    assert {:cancel, :public_visibility_withdrawn} = PublisherWorker.perform(job)
  end

  test "group moderation wrappers are not mistaken for withdrawn status objects" do
    source = insert(:note_activity)

    for type <- ["Add", "Remove", "Block", "Undo", "Delete", "Lock"] do
      data =
        source.data
        |> Map.put("type", "Announce")
        |> Map.put("object", %{
          "type" => type,
          "id" => "https://group.example/control",
          "object" => source.actor
        })

      assert {:ok, stored} = source |> Ecto.Changeset.change(data: data) |> Repo.update()
      assert {:ok, job} = Federator.publish(stored)

      with_mock Federator, [:passthrough], perform: fn :publish, _activity, _opts -> :ok end do
        assert :ok = PublisherWorker.perform(job)
      end
    end
  end

  test "wrapped Create and activity URI boosts retain current status grant checks" do
    source = insert(:note_activity)
    object = Object.normalize(source, fetch: false)
    private = object.data |> Map.put("to", [source.actor]) |> Map.put("cc", [])
    assert {:ok, _} = object |> Ecto.Changeset.change(data: private) |> Repo.update()

    for reference <- [source.data["id"], source.data] do
      data = source.data |> Map.put("type", "Announce") |> Map.put("object", reference)

      job = %Oban.Job{
        args: %{
          "op" => "publish_one",
          "module" => "Elixir.Pleroma.Web.ActivityPub.Publisher",
          "params" => %{"id" => data["id"], "json" => Jason.encode!(data)}
        }
      }

      assert {:cancel, :public_visibility_withdrawn} = PublisherWorker.perform(job)
    end
  end
end

# end of announce_withdrawal_test.exs
