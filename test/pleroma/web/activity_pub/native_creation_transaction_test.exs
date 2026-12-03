# Unfathomably BE
# ----------------
#
# File: native_creation_transaction_test.exs
#
# Purpose:
#   Prove that native object publication has one owning commit boundary.
#
# Responsibilities:
#   - keep model companions and required protocol requests with their root post
#   - reject failed publication without committed rows, jobs or live events
#   - preserve complete metadata, access policy and successful streaming
#
# This file intentionally does not contact peers or write production data.

defmodule Pleroma.Web.ActivityPub.NativeCreationTransactionTest do
  use Pleroma.Web.ConnCase

  import Ecto.Query
  import ExUnit.CaptureLog
  import Mock
  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Notification
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActorExtensions
  alias Pleroma.Web.ActivityPub.MRF
  alias Pleroma.Web.ActivityPub.NativeModelActor
  alias Pleroma.Web.ActivityPub.NativeObject
  alias Pleroma.Web.ActivityPub.SideEffects
  alias Pleroma.Web.Federator

  @moduletag needs_streamer: true

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :federating], true)
    clear_config([:pipeline, :side_effects], SideEffects)
    clear_config([:pipeline, :federator], Federator)
    clear_config([:pipeline, :mrf], MRF)
    oauth_access(["write:statuses"])
  end

  test "model provisioning refusal rolls back all publication rows", %{conn: conn, user: user} do
    parent = self()
    before = publication_counts(user)

    mocks = [
      {ActorExtensions, [:passthrough],
       [
         valid?: fn extensions ->
           if extensions["f3di:concreteType"] == "3DModel",
             do: false,
             else: :meck.passthrough([extensions])
         end
       ]},
      commit_spy(parent)
    ]

    capture_log(fn ->
      with_mocks mocks do
        conn |> post(native_path(), model_params()) |> json_response(422)
      end
    end)

    assert publication_counts(user) == before
    refute_receive {:native_commit_effect, _}
  end

  test "model link refusal rolls back the uncommitted actor without a Delete", %{
    conn: conn,
    user: user
  } do
    parent = self()
    before = publication_counts(user)

    mocks = [
      {Object, [:passthrough],
       [
         update_and_set_cache: fn changeset ->
           case changeset.changes[:data] do
             %{"modelActor" => actor_id, "id" => object_id} ->
               send(parent, {:model_link_refused, object_id, actor_id})
               {:error, :model_link_refused}

             _other ->
               :meck.passthrough([changeset])
           end
         end
       ]},
      {Federator, [:passthrough],
       [
         publish: fn activity ->
           send(parent, {:unexpected_delivery, activity})
           :ok
         end
       ]},
      commit_spy(parent)
    ]

    capture_log(fn ->
      with_mocks mocks do
        conn |> post(native_path(), model_params()) |> json_response(422)
      end
    end)

    assert_receive {:model_link_refused, object_id, actor_id}
    assert Object.get_by_ap_id(object_id) == nil
    assert Repo.get_by(User, ap_id: actor_id) == nil
    assert Cachex.get(:user_cache, "ap_id:#{actor_id}") == {:ok, nil}
    assert publication_counts(user) == before
    refute_receive {:unexpected_delivery, _}
    refute_receive {:native_commit_effect, _}
  end

  test "late publisher refusal rolls back objects actors and reserved jobs", %{
    conn: conn,
    user: user
  } do
    parent = self()
    before = publication_counts(user)

    mocks = [
      {Federator, [:passthrough],
       [
         publish: fn activity ->
           object = activity.data["object"]
           actor_id = object["modelActor"]
           assert is_binary(actor_id)
           assert %User{actor_type: "Service"} = Repo.get_by(User, ap_id: actor_id)
           reserve_test_job(activity)
           send(parent, {:publisher_refused, object["id"], actor_id})
           {:error, :publisher_refused}
         end
       ]},
      commit_spy(parent)
    ]

    capture_log(fn ->
      with_mocks mocks do
        conn |> post(native_path(), model_params()) |> json_response(422)
      end
    end)

    assert_receive {:publisher_refused, object_id, actor_id}
    assert Object.get_by_ap_id(object_id) == nil
    assert Repo.get_by(User, ap_id: actor_id) == nil
    assert Cachex.get(:user_cache, "ap_id:#{actor_id}") == {:ok, nil}
    assert publication_counts(user) == before
    refute_receive {:native_commit_effect, _}
  end

  test "model metadata is complete before delivery and live rendering", %{
    conn: conn,
    user: user
  } do
    parent = self()
    stream_token = insert(:oauth_token, user: user, scopes: ["read"])

    assert {:ok, _topic} =
             Pleroma.Web.Streamer.get_topic_and_add_socket("user", user, stream_token)

    response =
      with_mock Federator, [:passthrough],
        publish: fn activity ->
          object = activity.data["object"]
          send(parent, {:complete_model_delivery, object["id"], object["modelActor"]})
          :ok
        end do
        conn |> post(native_path(), model_params()) |> json_response(200)
      end

    object_id = response["uri"]
    response_id = response["id"]
    assert_receive {:complete_model_delivery, ^object_id, actor_id}
    assert is_binary(actor_id)
    assert %User{actor_type: "Service", invisible: true} = User.get_cached_by_ap_id(actor_id)

    # Delivery is asynchronous; use the existing integration suite's bounded wait.
    assert_receive {:render_with_user, Pleroma.Web.StreamerView, "update.json",
                    %{id: ^response_id, object: %Object{data: %{"modelActor" => ^actor_id}}},
                    _topic},
                   2_000
  end

  test "outer rollback discards successful native creates and commit effects", %{user: user} do
    parent = self()
    before = publication_counts(user)

    with_mocks [commit_spy(parent)] do
      assert {:error, :outer_refusal} =
               Repo.transaction(fn ->
                 assert {:ok, activity} = NativeObject.create(user, model_params())
                 object_id = activity.object.data["id"]
                 actor_id = activity.object.data["modelActor"]
                 assert %Object{} = Object.get_by_ap_id(object_id)
                 assert %User{} = Repo.get_by(User, ap_id: actor_id)
                 assert Cachex.get(:user_cache, "ap_id:#{actor_id}") == {:ok, nil}
                 refute_receive {:native_commit_effect, _}
                 send(parent, {:rolled_back_model, object_id, actor_id})
                 Repo.rollback(:outer_refusal)
               end)
    end

    assert_receive {:rolled_back_model, object_id, actor_id}
    assert Object.get_by_ap_id(object_id) == nil
    assert Repo.get_by(User, ap_id: actor_id) == nil
    assert Cachex.get(:user_cache, "ap_id:#{actor_id}") == {:ok, nil}
    assert publication_counts(user) == before
    refute_receive {:native_commit_effect, _}
  end

  test "outer commit publishes effects only after native rows exist", %{user: user} do
    parent = self()

    with_mock SideEffects, [:passthrough],
      handle_after_transaction: fn meta ->
        activity =
          Repo.one(
            from(a in Activity,
              where: a.actor == ^user.ap_id,
              where: fragment("?->>'type' = 'Create'", a.data),
              order_by: [desc: a.id],
              limit: 1
            )
          )
          |> then(&Activity.get_by_id_with_object(&1.id))

        actor = Repo.get_by(User, ap_id: activity.object.data["modelActor"])

        send(
          parent,
          {:committed_native_rows, Repo.in_transaction?(), activity.id, actor.actor_type}
        )

        meta
      end do
      assert {:ok, activity} =
               Repo.transaction(fn ->
                 assert {:ok, activity} = NativeObject.create(user, model_params())
                 refute_receive {:committed_native_rows, _, _, _}
                 activity
               end)

      assert_receive {:committed_native_rows, false, activity_id, "Service"}
      assert activity_id == activity.id
    end
  end

  test "required request failure rolls back the Smithereen root", %{conn: conn, user: user} do
    group = insert(:user, local: false, actor_type: "Group")
    params = smithereen_params(group)
    assert_required_request_rollback(conn, user, params, "TopicCreationRequest")
  end

  test "required request failure rolls back a ForgeFed Ticket", %{conn: conn, user: user} do
    tracker = insert(:user, local: false, actor_type: "TicketTracker")
    assert_required_request_rollback(conn, user, tracker_params(tracker), "Offer")
  end

  test "required request rejection remains a client error", %{conn: conn, user: user} do
    tracker = insert(:user, local: false, actor_type: "TicketTracker")
    parent = self()
    before = publication_counts(user)

    mocks = [
      {MRF, [:passthrough],
       [
         pipeline_filter: fn message, meta ->
           if message["type"] == "Offer",
             do: {:reject, "Tracker request refused", meta},
             else: :meck.passthrough([message, meta])
         end
       ]},
      commit_spy(parent)
    ]

    with_mocks mocks do
      response = conn |> post(native_path(), tracker_params(tracker)) |> json_response(422)
      assert response["error"] == "Tracker request refused"
    end

    assert publication_counts(user) == before
    refute_receive {:native_commit_effect, _}
  end

  test "root policy rejection does not commit a native draft", %{conn: conn, user: user} do
    parent = self()
    before = publication_counts(user)

    mocks = [
      {MRF, [:passthrough],
       [pipeline_filter: fn _message, meta -> {:reject, "Native publication refused", meta} end]},
      commit_spy(parent)
    ]

    with_mocks mocks do
      response = conn |> post(native_path(), model_params()) |> json_response(422)
      assert response["error"] == "Native publication refused"
    end

    assert publication_counts(user) == before
    refute_receive {:native_commit_effect, _}
  end

  test "remote model objects cannot request local companion provisioning", %{user: user} do
    object = remote_model_object()
    activity = %Activity{local: false, data: %{"actor" => "https://models.example/users/maker"}}
    meta = [local: false, native_creation_owner: user]
    before = publication_counts(user)

    assert {:error, :invalid_native_creation_owner} =
             NativeModelActor.prepare_for_creation(activity, object, meta)

    assert publication_counts(user) == before
  end

  test "wire-shaped owner properties never enable a local model actor", %{user: user} do
    object = remote_model_object()

    activity = %Activity{
      local: false,
      data: %{
        "actor" => "https://models.example/users/maker",
        "native_creation_owner" => user.ap_id
      }
    }

    meta = [local: false]
    before = publication_counts(user)

    assert {:ok, ^object, ^meta} =
             NativeModelActor.prepare_for_creation(activity, object, meta)

    assert publication_counts(user) == before
  end

  test "companion owner must match the persisted local Create actor", %{user: user} do
    object = remote_model_object()
    activity = %Activity{local: true, data: %{"actor" => "https://local.example/users/other"}}
    meta = [local: true, native_creation_owner: user]
    before = publication_counts(user)

    assert {:error, :invalid_native_creation_owner} =
             NativeModelActor.prepare_for_creation(activity, object, meta)

    assert publication_counts(user) == before
  end

  test "successful compound requests commit with their root post", %{user: user} do
    group = insert(:user, local: false, actor_type: "Group")
    tracker = insert(:user, local: false, actor_type: "TicketTracker")

    for {params, type} <- [
          {smithereen_params(group), "TopicCreationRequest"},
          {tracker_params(tracker), "Offer"}
        ] do
      assert {:ok, activity} = NativeObject.create(user, params)
      object_id = activity.object.data["id"]

      request =
        Repo.one(
          from(a in Activity,
            where: a.actor == ^user.ap_id,
            where: fragment("?->>'type' = ?", a.data, ^type),
            order_by: [desc: a.id],
            limit: 1
          )
        )

      assert %Activity{} = request
      assert %Object{} = Object.get_by_ap_id(object_id)

      if type == "Offer",
        do: assert(request.data["context"] == object_id),
        else: assert(request.data["object"]["id"] == object_id)
    end
  end

  test "unlisted models retain their discovery boundary after atomic creation", %{
    conn: conn
  } do
    params = Map.put(model_params(), "visibility", "unlisted")
    response = conn |> post(native_path(), params) |> json_response(200)
    object = Object.get_by_ap_id(response["uri"])
    actor = User.get_cached_by_ap_id(object.data["modelActor"])

    assert object.data["indexable"] == false
    assert object.data["discoverable"] == false
    assert actor.is_indexable == false
    assert actor.is_discoverable == false
    assert actor.invisible == true
  end

  defp assert_required_request_rollback(conn, user, params, request_type) do
    parent = self()
    before = publication_counts(user)

    mocks = [
      {Federator, [:passthrough],
       [
         publish: fn activity ->
           reserve_test_job(activity)

           if activity.data["type"] == request_type do
             send(parent, {:required_request_refused, request_type})
             {:error, :required_request_refused}
           else
             :ok
           end
         end
       ]},
      commit_spy(parent)
    ]

    capture_log(fn ->
      with_mocks mocks do
        conn |> post(native_path(), params) |> json_response(422)
      end
    end)

    assert_receive {:required_request_refused, ^request_type}
    assert publication_counts(user) == before
    refute_receive {:native_commit_effect, _}
  end

  defp commit_spy(parent) do
    {SideEffects, [:passthrough],
     [
       handle_after_transaction: fn meta ->
         send(parent, {:native_commit_effect, meta})
         meta
       end
     ]}
  end

  # Deliberately reserve a real private SQL job before returning a fake adapter
  # failure. Its rollback proves more than a mock which never writes an outbox.
  defp reserve_test_job(activity) do
    %{"activity_id" => activity.data["id"]}
    |> Oban.Job.new(queue: "publisher", worker: "Pleroma.Workers.PublisherWorker")
    |> Repo.insert!()
  end

  defp publication_counts(user) do
    %{
      activities: Repo.aggregate(Activity, :count),
      objects: Repo.aggregate(Object, :count),
      actors: Repo.aggregate(User, :count),
      notifications: Repo.aggregate(Notification, :count),
      jobs: Repo.aggregate(Oban.Job, :count),
      author_notes: Repo.get!(User, user.id).note_count
    }
  end

  defp native_path, do: "/api/v1/discovery/native-objects"

  defp model_params do
    %{
      "content" => "A printable enclosure with a stable followable model identity.",
      "fields" => %{"file_format" => "STL", "printable" => true},
      "reference_url" => "https://models.example/objects/enclosure.stl",
      "template" => "models",
      "title" => "Atomic enclosure",
      "visibility" => "public"
    }
  end

  defp smithereen_params(group) do
    %{
      "content" => "The opening message must remain with its topic request.",
      "fields" => %{"target_group" => group.ap_id},
      "template" => "smithereen_topic",
      "title" => "Atomic board topic",
      "visibility" => "public"
    }
  end

  defp tracker_params(tracker) do
    %{
      "content" => "The local ticket must remain with its required tracker offer.",
      "fields" => %{"repository" => tracker.ap_id, "ticket_kind" => "bug"},
      "template" => "software",
      "title" => "Atomic tracker ticket",
      "visibility" => "public"
    }
  end

  defp remote_model_object do
    %Object{
      data: %{
        "id" => "https://models.example/objects/remote",
        "f3di:concreteType" => "3DModel",
        "f3di:compatibilityNote" => true
      }
    }
  end
end

# end of native_creation_transaction_test.exs
