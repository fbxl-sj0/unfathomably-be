# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Group Update federation tests
#
# These tests verify capability-selected Event and Video Update delivery. They
# do not test object edit authorization, which belongs to CommonAPI controller
# tests.

defmodule Pleroma.Web.ActivityPub.GroupUpdateFanoutTest do
  use Pleroma.DataCase
  use Oban.Testing, repo: Pleroma.Repo

  import Pleroma.Factory

  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.GroupUpdateFanout
  alias Pleroma.Web.ActivityPub.Utils
  alias Pleroma.Workers.PublisherWorker

  require Pleroma.Constants

  setup do
    clear_config([:instance, :federating], true)
    clear_config([:mrf, :policies])
    clear_config([:mrf_keyword])
  end

  test "directly delivers Event Updates only to followers advertising Event collections" do
    author = insert(:user)

    group =
      insert(:user,
        actor_type: "Group",
        nickname: "calendar",
        follower_address: "https://localhost/users/calendar/followers"
      )

    shared_inbox = "https://events.example/inbox"

    event_follower_one =
      insert(:user,
        local: false,
        actor_type: "Group",
        nickname: "events-one@events.example",
        ap_id: "https://events.example/@events-one",
        inbox: "https://events.example/@events-one/inbox",
        shared_inbox: shared_inbox,
        actor_extensions: %{"events" => "https://events.example/@events-one/events"}
      )

    event_follower_two =
      insert(:user,
        local: false,
        actor_type: "Group",
        nickname: "events-two@events.example",
        ap_id: "https://events.example/@events-two",
        inbox: "https://events.example/@events-two/inbox",
        shared_inbox: shared_inbox,
        actor_extensions: %{
          "endpoints" => %{"events" => "https://events.example/@events-two/events"}
        }
      )

    event_host_person =
      insert(:user,
        local: false,
        actor_type: "Person",
        nickname: "organizer@events.example",
        ap_id: "https://events.example/@organizer",
        inbox: "https://events.example/@organizer/inbox",
        shared_inbox: shared_inbox,
        actor_extensions: %{}
      )

    ordinary_follower =
      insert(:user,
        local: false,
        actor_type: "Group",
        nickname: "forum@forum.example",
        ap_id: "https://forum.example/c/forum",
        inbox: "https://forum.example/c/forum/inbox",
        shared_inbox: "https://forum.example/inbox",
        actor_extensions: %{"posts" => "https://forum.example/c/forum/posts"}
      )

    assert {:ok, _, _} = User.follow(event_follower_one, group, :follow_accept)
    assert {:ok, _, _} = User.follow(event_follower_two, group, :follow_accept)
    assert {:ok, _, _} = User.follow(event_host_person, group, :follow_accept)
    assert {:ok, _, _} = User.follow(ordinary_follower, group, :follow_accept)

    event_id = Utils.generate_object_id()

    assert {:ok, activity} =
             ActivityPub.insert(
               %{
                 "id" => Utils.generate_activity_id(),
                 "type" => "Update",
                 "actor" => author.ap_id,
                 "object" => %{
                   "id" => event_id,
                   "type" => "Event",
                   "actor" => author.ap_id,
                   "attributedTo" => group.ap_id,
                   "name" => "Revised event"
                 },
                 "to" => [group.ap_id],
                 "cc" => [Pleroma.Constants.as_public()]
               },
               true
             )

    assert is_binary(activity.data["object"])

    assert %{^shared_inbox => planned_followers} =
             GroupUpdateFanout.delivery_plan(group, activity)

    assert MapSet.new(Enum.map(planned_followers, & &1.id)) ==
             MapSet.new([event_follower_one.id, event_follower_two.id, event_host_person.id])

    assert :ok = GroupUpdateFanout.fan_out(group, activity)

    jobs = all_enqueued(worker: PublisherWorker)

    direct_jobs =
      Enum.filter(jobs, fn job ->
        job.args["op"] == "publish_one" and
          job.args["params"]["inbox"] == shared_inbox
      end)

    assert [direct_job] = direct_jobs
    assert direct_job.args["params"]["actor_id"] == author.id

    payload = Jason.decode!(direct_job.args["params"]["json"])

    assert payload["id"] == activity.data["id"]
    assert payload["type"] == "Update"
    assert payload["object"]["type"] == "Event"
    assert Pleroma.Constants.as_public() in payload["cc"]
    assert event_follower_one.ap_id in payload["cc"]
    assert event_follower_two.ap_id in payload["cc"]
    assert event_host_person.ap_id in payload["cc"]
    refute ordinary_follower.ap_id in payload["cc"]

    refute Enum.any?(jobs, fn job ->
             job.args["op"] == "publish_one" and
               job.args["params"]["inbox"] == ordinary_follower.shared_inbox
           end)

    assert Enum.any?(jobs, fn job -> job.args["op"] == "publish" end)
  end

  test "directly delivers Video Updates to external channel followers" do
    author = insert(:user)

    group =
      insert(:user,
        actor_type: "Group",
        nickname: "videos",
        follower_address: "https://localhost/users/videos/followers"
      )

    shared_inbox = "https://video.example/inbox"

    service_follower =
      insert(:user,
        local: false,
        actor_type: "Application",
        nickname: "video-service@video.example",
        ap_id: "https://video.example/accounts/service",
        inbox: "https://video.example/accounts/service/inbox",
        shared_inbox: shared_inbox
      )

    person_follower =
      insert(:user,
        local: false,
        actor_type: "Person",
        nickname: "viewer@video.example",
        ap_id: "https://video.example/accounts/viewer",
        inbox: "https://video.example/accounts/viewer/inbox",
        shared_inbox: shared_inbox
      )

    assert {:ok, _, _} = User.follow(service_follower, group, :follow_accept)
    assert {:ok, _, _} = User.follow(person_follower, group, :follow_accept)

    video_id = Utils.generate_object_id()

    assert {:ok, activity} =
             ActivityPub.insert(
               %{
                 "id" => Utils.generate_activity_id(),
                 "type" => "Update",
                 "actor" => author.ap_id,
                 "object" => %{
                   "id" => video_id,
                   "type" => "Video",
                   "actor" => author.ap_id,
                   "attributedTo" => group.ap_id,
                   "name" => "Revised video"
                 },
                 "to" => [group.ap_id],
                 "cc" => [Pleroma.Constants.as_public()]
               },
               true
             )

    assert :ok = GroupUpdateFanout.fan_out(group, activity)

    jobs = all_enqueued(worker: PublisherWorker)

    assert [direct_job] =
             Enum.filter(jobs, fn job ->
               job.args["op"] == "publish_one" and
                 job.args["params"]["inbox"] == shared_inbox
             end)

    payload = Jason.decode!(direct_job.args["params"]["json"])

    assert payload["type"] == "Update"
    assert payload["object"]["type"] == "Video"
    assert service_follower.ap_id in payload["cc"]
    assert person_follower.ap_id in payload["cc"]
    assert Enum.any?(jobs, fn job -> job.args["op"] == "publish" end)
  end

  test "directly delivers discussion Updates without exposing group followers" do
    author = insert(:user)

    group =
      insert(:user,
        actor_type: "Group",
        nickname: "discussion",
        follower_address: "https://localhost/users/discussion/followers"
      )

    shared_inbox = "https://forum.example/inbox"

    follower_one =
      insert(:user,
        local: false,
        actor_type: "Person",
        nickname: "reader-one@forum.example",
        ap_id: "https://forum.example/users/reader-one",
        inbox: "https://forum.example/users/reader-one/inbox",
        shared_inbox: shared_inbox
      )

    follower_two =
      insert(:user,
        local: false,
        actor_type: "Person",
        nickname: "reader-two@forum.example",
        ap_id: "https://forum.example/users/reader-two",
        inbox: "https://forum.example/users/reader-two/inbox",
        shared_inbox: shared_inbox
      )

    assert {:ok, _, _} = User.follow(follower_one, group, :follow_accept)
    assert {:ok, _, _} = User.follow(follower_two, group, :follow_accept)

    post_id = Utils.generate_object_id()

    assert {:ok, activity} =
             ActivityPub.insert(
               %{
                 "id" => Utils.generate_activity_id(),
                 "type" => "Update",
                 "actor" => author.ap_id,
                 "object" => %{
                   "id" => post_id,
                   "type" => "Note",
                   "actor" => author.ap_id,
                   "attributedTo" => group.ap_id,
                   "content" => "Revised discussion post"
                 },
                 "to" => [group.ap_id],
                 "cc" => [Pleroma.Constants.as_public()]
               },
               true
             )

    assert :ok = GroupUpdateFanout.fan_out(group, activity)

    jobs = all_enqueued(worker: PublisherWorker)

    assert [direct_job] =
             Enum.filter(jobs, fn job ->
               job.args["op"] == "publish_one" and
                 job.args["params"]["inbox"] == shared_inbox
             end)

    assert direct_job.args["params"]["actor_id"] == author.id

    payload = direct_job.args["params"]["json"]

    assert payload["type"] == "Update"
    assert payload["object"]["type"] == "Note"
    assert Pleroma.Constants.as_public() in payload["cc"]

    for follower <- [follower_one, follower_two] do
      refute follower.ap_id in List.wrap(payload["to"])
      refute follower.ap_id in List.wrap(payload["cc"])
      refute follower.ap_id in List.wrap(payload["bcc"])
    end

    refute Map.has_key?(payload, "bcc")
    assert Enum.any?(jobs, fn job -> job.args["op"] == "publish" end)
  end
end

# end of web/activity_pub/group_update_fanout_test.exs
