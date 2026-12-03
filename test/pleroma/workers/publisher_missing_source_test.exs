# Unfathomably BE - publisher_missing_source_test.exs
# Verifies that retired publication sources cannot select unrelated activities.
# Covers terminal queue outcomes and identity isolation, not live HTTP delivery,
# signature algorithms or administrator database corruption recovery.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.PublisherMissingSourceTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Activity
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.Publisher
  alias Pleroma.Web.Federator
  alias Pleroma.Workers.PublisherWorker

  import Mock
  import Pleroma.Factory

  setup do
    clear_config([:instance, :federating], true)
    unrelated = insert(:note_activity)
    retired = insert(:note_activity)
    Repo.delete!(retired)
    %{unrelated: unrelated, retired: retired}
  end

  test "a missing fanout source is cancelled without publishing an unrelated activity", %{
    unrelated: unrelated,
    retired: retired
  } do
    with_mock Federator, [:passthrough], publish: fn _ -> flunk("unexpected publication") end do
      job = %Oban.Job{args: %{"op" => "publish", "activity_id" => retired.id}}
      assert {:cancel, :activity_not_found} = PublisherWorker.perform(job)
      assert Repo.get!(Activity, unrelated.id).data == unrelated.data
      refute called(Federator.publish(:_))
    end
  end

  test "a missing Create is not resurrected by its snapshot or replaced with another source", %{
    unrelated: unrelated,
    retired: retired
  } do
    with_mock Federator, [:passthrough], publish: fn _ -> flunk("unexpected publication") end do
      job = %Oban.Job{
        args: %{
          "op" => "publish",
          "activity_id" => retired.id,
          "activity_data" => retired.data
        }
      }

      assert {:cancel, :activity_not_found} = PublisherWorker.perform(job)
      assert Repo.get(Activity, retired.id) == nil
      assert Repo.get!(Activity, unrelated.id).data == unrelated.data
      refute called(Federator.publish(:_))
    end
  end

  test "an unreadable delivery payload terminates before invoking its publisher", %{
    unrelated: unrelated,
    retired: retired
  } do
    with_mock Publisher, [:passthrough], publish_one: fn _ -> flunk("unexpected delivery") end do
      job = %Oban.Job{
        args: %{
          "op" => "publish_one",
          "module" => Atom.to_string(Publisher),
          "params" => %{"id" => retired.data["id"], "json" => "{not JSON"}
        }
      }

      assert {:cancel, :invalid_activity_data} = PublisherWorker.perform(job)
      assert Repo.get!(Activity, unrelated.id).data == unrelated.data
      refute called(Publisher.publish_one(:_))
    end
  end

  test "malformed source identifiers terminate instead of crashing queue retries", %{
    unrelated: unrelated
  } do
    with_mock Federator, [:passthrough], publish: fn _ -> flunk("unexpected publication") end do
      for id <- [
            nil,
            true,
            %{},
            [],
            0,
            "",
            "undefined",
            "not-a-flake",
            <<0xFF>>,
            String.duplicate("9", 129)
          ] do
        job = %Oban.Job{args: %{"op" => "publish", "activity_id" => id}}
        assert {:cancel, _reason} = PublisherWorker.perform(job)
      end

      assert Repo.get!(Activity, unrelated.id).data == unrelated.data
      refute called(Federator.publish(:_))
    end
  end
end

# end of publisher_missing_source_test.exs
