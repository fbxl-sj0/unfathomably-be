# Project: Unfathomably backend
# File: test/pleroma/web/activity_pub/pipeline_actor_delete_delivery_test.exs
# Purpose: Keep account deletion and its durable delivery in one transaction.
# Responsibilities: Cover queue failures, ordering, rollback and cache recovery.
# This file does not contact peers or modify production identities.

defmodule Pleroma.Web.ActivityPub.PipelineActorDeleteDeliveryTest do
  use Pleroma.DataCase, async: false

  alias Oban.Job
  alias Pleroma.Activity
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Builder
  alias Pleroma.Web.ActivityPub.Pipeline
  alias Pleroma.Web.ActivityPub.SideEffects
  alias Pleroma.Web.Federator

  import Mock
  import Pleroma.Factory

  defmodule RejectingSideEffects do
    @moduledoc false
    def handle(_activity, _meta), do: {:error, :side_effects_failed}
  end

  defmodule PostPurgeFailure do
    @moduledoc false

    def handle(activity, meta) do
      {:ok, _activity, _meta} = SideEffects.handle(activity, meta)
      {:error, :post_purge_failure}
    end
  end

  # These adapters isolate post-persistence ordering, not wire authorization.
  # Authorization remains covered by the native delete privilege regressions.
  defmodule PassthroughValidator do
    @moduledoc false
    def validate(data, meta), do: {:ok, data, meta}
  end

  defmodule PassthroughMRF do
    @moduledoc false
    def pipeline_filter(data, meta), do: {:ok, data, meta}
  end

  defmodule PassthroughEffects do
    @moduledoc false
    def handle(activity, meta), do: {:ok, activity, meta}
    def handle_after_transaction(meta), do: meta
  end

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :federating], true)
    :ok
  end

  test "an enqueue error cannot purge the account or commit its Delete" do
    user = insert(:user)
    {:ok, data, _meta} = Builder.delete(user, user.ap_id)
    jobs_before = Repo.aggregate(Job, :count, :id)

    with_mock Federator, [:passthrough],
      publish: fn _activity -> {:error, :queue_unavailable} end do
      assert {:error, {:federation, {:error, {:federation_enqueue_failed, :queue_unavailable}}}} =
               Pipeline.common_pipeline(data, local: true)
    end

    assert Repo.get!(User, user.id).is_active
    assert User.get_cached_by_ap_id(user.ap_id).is_active
    refute Activity.get_by_ap_id(data["id"])
    assert Repo.aggregate(Job, :count, :id) == jobs_before
  end

  test "an invalid publisher result cannot leave a locally deleted account" do
    user = insert(:user)
    {:ok, data, _meta} = Builder.delete(user, user.ap_id)

    with_mock Federator, [:passthrough], publish: fn _activity -> nil end do
      assert {:error, {:federation, {:error, {:invalid_federation_enqueue_result, nil}}}} =
               Pipeline.common_pipeline(data, local: true)
    end

    assert Repo.get!(User, user.id).is_active
    assert User.get_cached_by_ap_id(user.ap_id).is_active
    refute Activity.get_by_ap_id(data["id"])
  end

  test "delivery is reserved before purge and enqueued exactly once" do
    user = insert(:user)
    {:ok, data, _meta} = Builder.delete(user, user.ap_id)

    with_mock Federator, [:passthrough],
      publish: fn activity ->
        assert Repo.get!(User, user.id).is_active
        result = :meck.passthrough([activity])
        send(self(), :delivery_reserved)
        result
      end do
      assert {:ok, activity, _meta} = Pipeline.common_pipeline(data, local: true)
      assert_received :delivery_reserved
      refute_received :delivery_reserved

      job =
        Job
        |> where([job], job.worker == "Pleroma.Workers.PublisherWorker")
        |> where([job], fragment("?->>'activity_id' = ?", job.args, ^activity.id))
        |> Repo.one!()

      assert job.args["activity_data"]["id"] == data["id"]
      refute Repo.get!(User, user.id).is_active
    end
  end

  test "a later side-effect rejection rolls back the reserved delivery and Delete" do
    user = insert(:user)
    {:ok, data, _meta} = Builder.delete(user, user.ap_id)
    jobs_before = Repo.aggregate(Job, :count, :id)
    clear_config([:pipeline, :side_effects], RejectingSideEffects)

    with_mock Federator, [:passthrough],
      publish: fn activity ->
        result = :meck.passthrough([activity])
        send(self(), :delivery_reserved)
        result
      end do
      assert {:error, {:side_effects, {:error, :side_effects_failed}}} =
               Pipeline.common_pipeline(data, local: true)

      assert_received :delivery_reserved
    end

    assert Repo.get!(User, user.id).is_active
    refute Activity.get_by_ap_id(data["id"])
    assert Repo.aggregate(Job, :count, :id) == jobs_before
  end

  test "rollback after purge restores both the database and cached identity" do
    user = insert(:user)
    {:ok, data, _meta} = Builder.delete(user, user.ap_id)
    jobs_before = Repo.aggregate(Job, :count, :id)
    clear_config([:pipeline, :side_effects], PostPurgeFailure)

    assert {:error, {:side_effects, {:error, :post_purge_failure}}} =
             Pipeline.common_pipeline(data, local: true)

    assert Repo.get!(User, user.id).is_active
    assert User.get_cached_by_ap_id(user.ap_id).is_active
    refute Activity.get_by_ap_id(data["id"])
    assert Repo.aggregate(Job, :count, :id) == jobs_before
  end

  test "explicitly disabled federation still permits local account deletion" do
    user = insert(:user)
    {:ok, data, _meta} = Builder.delete(user, user.ap_id)
    clear_config([:instance, :federating], false)

    with_mock Federator, [:passthrough],
      publish: fn _activity -> raise "disabled federation must not enqueue delivery" end do
      assert {:ok, _activity, _meta} = Pipeline.common_pipeline(data, local: true)
    end

    refute Repo.get!(User, user.id).is_active
  end

  test "remote Deletes do not resolve target actors after persistence" do
    actor = insert(:user, local: false)
    target = "https://remote.example/objects/remote-delete-target"
    clear_config([:pipeline, :object_validator], PassthroughValidator)
    clear_config([:pipeline, :mrf], PassthroughMRF)
    clear_config([:pipeline, :side_effects], PassthroughEffects)

    data = %{
      "id" => "https://remote.example/activities/delete-target",
      "type" => "Delete",
      "actor" => actor.ap_id,
      "object" => target,
      "to" => ["https://www.w3.org/ns/activitystreams#Public"],
      "cc" => []
    }

    with_mock User, [:passthrough],
      get_cached_by_ap_id: fn ap_id ->
        if ap_id == target do
          raise "remote Delete unexpectedly resolved a target actor"
        end

        :meck.passthrough([ap_id])
      end do
      assert {:ok, _activity, _meta} = Pipeline.common_pipeline(data, local: false)
    end
  end
end

# end of test/pleroma/web/activity_pub/pipeline_actor_delete_delivery_test.exs
