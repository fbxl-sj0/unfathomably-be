# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.PublisherWorkerTest do
  use Pleroma.DataCase, async: false
  use Oban.Testing, repo: Pleroma.Repo

  import Pleroma.Factory
  import Mock

  alias Pleroma.Activity
  alias Pleroma.Instances
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.Builder
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.Federator
  alias Pleroma.Workers.PublisherWorker

  setup do: clear_config([:instance, :federating], true)

  defp policy_delivery_job(activity, inbox) do
    %Oban.Job{
      args: %{
        "op" => "publish_one",
        "module" => "Elixir.Pleroma.Web.ActivityPub.Publisher",
        "params" => %{
          "id" => activity.data["id"],
          "inbox" => inbox,
          "json" => Jason.encode!(activity.data)
        }
      }
    }
  end

  describe "backoff/1" do
    test "caps publisher retry delays at one day" do
      assert PublisherWorker.backoff(%Oban.Job{attempt: 1_000}) == 24 * 60 * 60
    end

    test "allows full fanout longer than a single inbox delivery" do
      assert PublisherWorker.timeout(%Oban.Job{args: %{"op" => "publish"}}) ==
               :timer.minutes(5)

      assert PublisherWorker.timeout(%Oban.Job{args: %{"op" => "publish_one"}}) ==
               :timer.seconds(60)
    end
  end

  describe "Oban job priority:" do
    setup do
      user = insert(:user)

      {:ok, post} = CommonAPI.post(user, %{status: "Regrettable post"})
      object = Object.normalize(post, fetch: false)
      {:ok, delete_data, _meta} = Builder.delete(user, object.data["id"])
      {:ok, delete, _meta} = ActivityPub.persist(delete_data, local: true)

      %{
        post: post,
        delete: delete
      }
    end

    test "Deletions are lower priority", %{delete: delete} do
      assert {:ok, %Oban.Job{priority: 3}} = Federator.publish(delete)
    end

    test "Creates are normal priority", %{post: post} do
      assert {:ok, %Oban.Job{priority: 0}} = Federator.publish(post)
    end
  end

  describe "transient activity data" do
    test "keeps embedded Undo objects across the deferred publish job" do
      activity = insert(:note_activity)

      data =
        activity.data
        |> Map.put("type", "Undo")
        |> Map.put("object", %{
          "id" => "https://remote.example/activities/like/1",
          "type" => "Like",
          "actor" => activity.actor,
          "object" => "https://remote.example/post/1"
        })

      activity = %{activity | data: data}

      assert {:ok, %Oban.Job{args: %{"activity_data" => %{"object" => %{"type" => "Like"}}}}} =
               Federator.publish(activity)
    end

    test "keeps actor Delete data across actor cleanup" do
      actor = insert(:user)
      {:ok, delete_data, _meta} = Builder.delete(actor, actor.ap_id)
      {:ok, delete, _meta} = ActivityPub.persist(delete_data, local: true)

      assert {:ok,
              %Oban.Job{
                args: %{
                  "activity_id" => activity_id,
                  "activity_data" => %{
                    "type" => "Delete",
                    "actor" => actor_id,
                    "object" => object_id
                  }
                }
              }} = Federator.publish(delete)

      assert activity_id == delete.id
      assert actor_id == actor.ap_id
      assert object_id == actor.ap_id
    end

    test "cancels publish jobs for missing activities" do
      activity = insert(:note_activity)
      {:ok, _activity} = Repo.delete(activity)

      job = %Oban.Job{args: %{"op" => "publish", "activity_id" => activity.id}}

      assert {:cancel, :activity_not_found} = PublisherWorker.perform(job)
    end

    test "restores a missing actor Delete from its durable publish snapshot" do
      actor = insert(:user)

      data = %{
        "id" => actor.ap_id <> "/delete",
        "type" => "Delete",
        "actor" => actor.ap_id,
        "object" => actor.ap_id,
        "to" => [actor.follower_address]
      }

      job = %Oban.Job{
        args: %{
          "op" => "publish",
          "activity_id" => Ecto.UUID.generate(),
          "activity_data" => data
        }
      }

      with_mock Federator,
        perform: fn :publish, activity, [] ->
          assert activity.data == data
          assert activity.actor == actor.ap_id
          assert activity.local
          assert activity.recipients == [actor.follower_address]
          {:ok, :published}
        end do
        assert {:ok, :published} = PublisherWorker.perform(job)
      end
    end

    test "does not restore a missing Create from a publish snapshot" do
      activity = insert(:note_activity)
      {:ok, _activity} = Repo.delete(activity)

      job = %Oban.Job{
        args: %{
          "op" => "publish",
          "activity_id" => activity.id,
          "activity_data" => activity.data
        }
      }

      assert {:cancel, :activity_not_found} = PublisherWorker.perform(job)
    end

    test "does not restore an object Delete from a publish snapshot" do
      actor = insert(:user)

      data = %{
        "id" => actor.ap_id <> "/delete-object",
        "type" => "Delete",
        "actor" => actor.ap_id,
        "object" => actor.ap_id <> "/objects/1"
      }

      job = %Oban.Job{
        args: %{
          "op" => "publish",
          "activity_id" => Ecto.UUID.generate(),
          "activity_data" => data
        }
      }

      assert {:cancel, :activity_not_found} = PublisherWorker.perform(job)
    end

    test "cancels a publish snapshot whose actor differs from the stored activity" do
      activity = insert(:note_activity)

      job = %Oban.Job{
        args: %{
          "op" => "publish",
          "activity_id" => activity.id,
          "activity_data" =>
            Map.put(activity.data, "actor", "https://foreign.example/users/other")
        }
      }

      assert {:cancel, :invalid_activity_data} = PublisherWorker.perform(job)
    end

    test "cancels a durable actor Delete when its signing actor is gone" do
      actor_id = "https://local.example/users/deleted"

      job = %Oban.Job{
        args: %{
          "op" => "publish",
          "activity_id" => Ecto.UUID.generate(),
          "activity_data" => %{
            "id" => actor_id <> "/delete",
            "type" => "Delete",
            "actor" => actor_id,
            "object" => actor_id,
            "to" => [actor_id <> "/followers"]
          }
        }
      }

      assert {:cancel, :actor_not_found} = PublisherWorker.perform(job)
    end

    test "cancels per-inbox Create deliveries inserted after deletion" do
      activity = insert(:note_activity)
      activity_id = activity.data["id"]
      {:ok, _activity} = Repo.delete(activity)

      job = %Oban.Job{
        args: %{
          "op" => "publish_one",
          "module" => "Elixir.Pleroma.Web.ActivityPub.Publisher",
          "params" => %{
            "actor_id" => insert(:user).id,
            "id" => activity_id,
            "inbox" => "https://remote.example/inbox",
            "json" => Jason.encode!(activity.data)
          }
        }
      }

      assert {:cancel, :activity_not_found} = PublisherWorker.perform(job)
    end

    test "records a successful Create delivery on the source activity" do
      activity = insert(:note_activity)

      job = %Oban.Job{
        args: %{
          "op" => "publish_one",
          "module" => "Elixir.Pleroma.Web.ActivityPub.Publisher",
          "params" => %{
            "actor_id" => insert(:user).id,
            "id" => activity.data["id"],
            "inbox" => "https://remote.example/inbox",
            "json" => Jason.encode!(activity.data)
          }
        }
      }

      with_mock Federator,
        perform: fn :publish_one, _module, _params -> {:ok, %{status: 202}} end do
        assert {:ok, %{status: 202}} = PublisherWorker.perform(job)
      end

      assert Activity.get_by_id(activity.id).federated
    end
  end

  describe "dormant instance delivery" do
    setup do
      clear_config([:instance, :dormant_instance_timeout_days], 1)
    end

    test "cancels already queued single-recipient deliveries to dormant instances" do
      Instances.set_unreachable("dormant.example", Instances.dormant_datetime_threshold())

      job = %Oban.Job{
        args: %{
          "op" => "publish_one",
          "module" => "Elixir.Pleroma.Web.ActivityPub.Publisher",
          "params" => %{"inbox" => "https://dormant.example/inbox"}
        }
      }

      assert {:cancel, :dormant_instance} = PublisherWorker.perform(job)
    end

    test "cancels publish_one jobs with unknown modules without creating atoms" do
      job = %Oban.Job{
        args: %{
          "op" => "publish_one",
          "module" => "Elixir.Pleroma.Does.Not.Exist",
          "params" => %{"inbox" => "https://example.com/inbox"}
        }
      }

      assert {:cancel, :unknown_atom} = PublisherWorker.perform(job)
    end

    test "cancels publish_one jobs with malformed params" do
      job = %Oban.Job{
        args: %{
          "op" => "publish_one",
          "module" => "Elixir.Pleroma.Web.ActivityPub.Publisher",
          "params" => %{"totally_unknown_param" => "value"}
        }
      }

      assert {:cancel, :unknown_param} = PublisherWorker.perform(job)
    end

    test "cancels malformed publisher jobs" do
      assert {:cancel, :bad_request} =
               PublisherWorker.perform(%Oban.Job{args: %{"op" => "publish_one"}})

      assert {:cancel, :bad_request} =
               PublisherWorker.perform(%Oban.Job{args: %{"op" => "unknown"}})
    end

    test "cancels unreadable per-inbox payloads before delivery" do
      for json <- ["{broken", "[]", ~s({"id":"https://local.example/activities/bad"}), nil] do
        job = %Oban.Job{
          args: %{
            "op" => "publish_one",
            "module" => "Elixir.Pleroma.Web.ActivityPub.Publisher",
            "params" => %{
              "id" => "https://local.example/activities/bad",
              "inbox" => "https://remote.example/inbox",
              "json" => json
            }
          }
        }

        assert {:cancel, :invalid_activity_data} = PublisherWorker.perform(job)
      end
    end
  end

  describe "delivery backoff" do
    test "snoozes a delivery for a peer's bounded Retry-After response" do
      job = %Oban.Job{
        args: %{
          "op" => "publish_one",
          "module" => "Elixir.Pleroma.Web.ActivityPub.Publisher",
          "params" => %{"inbox" => "https://remote.example/inbox"}
        }
      }

      with_mock Federator,
        perform: fn :publish_one, _module, _params ->
          {:error, %Tesla.Env{status: 429, headers: [{"retry-after", "120"}]}}
        end do
        assert {:snooze, 120} = PublisherWorker.perform(job)
      end
    end

    test "snoozes a queued delivery while its recently failing host is backed off" do
      inbox = "https://backed-off.example/inbox"

      assert {:ok, _instance} =
               Instances.record_delivery_failure(inbox, {:error, :timeout}, source: "publisher")

      job = %Oban.Job{
        id: 41,
        args: %{
          "op" => "publish_one",
          "module" => "Elixir.Pleroma.Web.ActivityPub.Publisher",
          "params" => %{"inbox" => inbox}
        }
      }

      assert {:snooze, seconds} = PublisherWorker.perform(job)
      assert seconds >= 60
      assert seconds <= 24 * 60 * 60 + 5 * 60
    end

    test "cancels permanent delivery failures" do
      job = %Oban.Job{
        args: %{
          "op" => "publish_one",
          "module" => "Elixir.Pleroma.Web.ActivityPub.Publisher",
          "params" => %{"inbox" => "https://remote.example/inbox"}
        }
      }

      with_mock Federator,
        perform: fn :publish_one, _module, _params ->
          {:error, {:error, :private_network_address}}
        end do
        assert {:cancel, :private_network_address} = PublisherWorker.perform(job)
      end

      with_mock Federator,
        perform: fn :publish_one, _module, _params ->
          {:error, %Tesla.Env{status: 421}}
        end do
        assert {:cancel, {:terminal_delivery_http_status, 421}} =
                 PublisherWorker.perform(job)
      end
    end

    test "cancels queued deliveries when the active accept list changes" do
      clear_config([:mrf, :policies], [Pleroma.Web.ActivityPub.MRF.SimplePolicy])
      clear_config([:mrf_simple, :accept], [{"friends.example", "trusted peer"}])
      activity = insert(:note_activity)

      assert {:cancel, :rejected} =
               PublisherWorker.perform(
                 policy_delivery_job(activity, "https://unknown.example/inbox")
               )
    end

    test "cancels queued private deliveries to newly quarantined instances" do
      clear_config([:instance, :quarantined_instances], [{"quarantined.example", "reason"}])
      actor = insert(:user)

      {:ok, activity} =
        CommonAPI.post(actor, %{status: "Private queued post", visibility: "private"})

      assert {:cancel, :rejected} =
               PublisherWorker.perform(
                 policy_delivery_job(activity, "https://quarantined.example/inbox")
               )
    end
  end
end
