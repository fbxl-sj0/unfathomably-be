# Unfathomably native resource availability
# File: native_resource_availability_test.exs
# Purpose: Keep committed parent policy authoritative despite stale caches.
# Owns private database rows and explicit stale-cache counterexamples.
# Does not publish objects, contact peers or certify every Worlds workflow.

defmodule Pleroma.Web.ActivityPub.NativeResourceAvailabilityTest do
  use Pleroma.DataCase, async: false

  require Pleroma.Constants

  import Ecto.Query
  import Mock
  import Pleroma.Factory

  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.NativeObjectResolver

  @public "https://www.w3.org/ns/activitystreams#Public"

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    %{viewer: insert(:user)}
  end

  test "a current public direct resource remains discoverable", %{viewer: viewer} do
    data = route()
    Repo.insert!(%Object{data: data})

    without_remote_fetch(fn ->
      assert {:ok, {:resource, resource}} = NativeObjectResolver.resolve(viewer, data["id"])
      assert resource.title == "Public trail"
      assert resource.family == "routes"
    end)
  end

  for withdrawal <- [:private, :blind, :tombstone] do
    test "a stale public object cannot bypass #{withdrawal}", %{viewer: viewer} do
      data = route()
      stale = Repo.insert!(%Object{data: data})

      current =
        case unquote(withdrawal) do
          :private -> Map.put(data, "to", ["https://routes.example/followers"])
          :blind -> Map.put(data, "bcc", [viewer.ap_id])
          :tombstone -> %{"id" => data["id"], "type" => "Tombstone", "formerType" => "Route"}
        end

      {1, _} =
        Repo.update_all(from(object in Object, where: object.id == ^stale.id),
          set: [data: current]
        )

      with_mock Object, [:passthrough], get_cached_by_ap_id: fn _ -> stale end do
        without_remote_fetch(fn ->
          assert {:error, :not_found} = NativeObjectResolver.resolve(viewer, data["id"])
        end)
      end
    end
  end

  test "a current public model actor remains discoverable", %{viewer: viewer} do
    actor = model()

    without_remote_fetch(fn ->
      assert {:ok, {:resource, resource}} = NativeObjectResolver.resolve(viewer, actor.ap_id)
      assert resource.title == "Public model"
      assert resource.family == "models"
    end)
  end

  for withdrawal <- [:private, :deactivated] do
    test "a stale public actor cannot bypass #{withdrawal}", %{viewer: viewer} do
      actor = model()

      changes =
        case unquote(withdrawal) do
          :private ->
            [
              actor_extensions:
                Map.put(actor.actor_extensions, "to", ["https://models.example/followers"])
            ]

          :deactivated ->
            [is_active: false]
        end

      {1, _} = Repo.update_all(from(user in User, where: user.id == ^actor.id), set: changes)

      with_mock User, [:passthrough], get_cached_by_ap_id: fn _ -> actor end do
        without_remote_fetch(fn ->
          assert {:error, :not_found} = NativeObjectResolver.resolve(viewer, actor.ap_id)
        end)
      end
    end
  end

  test "unaddressed actor resources use only anonymous metadata", %{viewer: viewer} do
    actor = unaddressed_model()
    public = public_actor(actor)

    with_anonymous_actor(actor, response(public), fn ->
      assert {:ok, {:resource, resource}} = NativeObjectResolver.resolve(viewer, actor.ap_id)
      assert resource.title == "Anonymous model title"
      assert resource.source_url =~ "/models/"
      refute inspect(resource) =~ "Signed-only"
    end)
  end

  test "missing anonymous fields never fall back to signed actor metadata", %{viewer: viewer} do
    actor = unaddressed_model()
    public = actor |> public_actor() |> Map.drop(["name", "summary", "preferredUsername"])

    with_anonymous_actor(actor, response(public), fn ->
      assert {:ok, {:resource, resource}} = NativeObjectResolver.resolve(viewer, actor.ap_id)
      refute inspect(resource) =~ "Signed-only"
      assert resource.source_url == actor.ap_id
    end)
  end

  for status <- [302, 401, 403, 404, 410, 500] do
    test "unaddressed actor metadata is withheld after anonymous HTTP #{status}", %{
      viewer: viewer
    } do
      actor = unaddressed_model()

      with_anonymous_actor(actor, {:ok, %Tesla.Env{status: unquote(status)}}, fn ->
        assert {:error, :not_found} = NativeObjectResolver.resolve(viewer, actor.ap_id)
      end)
    end
  end

  for invalid <- [:identity, :private, :blind, :tombstone, :malformed, :html] do
    test "an anonymous actor response rejects #{invalid}", %{viewer: viewer} do
      actor = unaddressed_model()
      public = public_actor(actor)

      wire =
        case unquote(invalid) do
          :identity ->
            response(Map.put(public, "id", "https://models.example/other"))

          :private ->
            response(Map.put(public, "to", ["https://models.example/followers"]))

          :blind ->
            response(Map.put(public, "bcc", [viewer.ap_id]))

          :tombstone ->
            response(%{"id" => actor.ap_id, "type" => "Tombstone"})

          :malformed ->
            {:ok,
             %Tesla.Env{
               status: 200,
               body: "{",
               headers: [{"content-type", "application/activity+json"}]
             }}

          :html ->
            {:ok,
             %Tesla.Env{
               status: 200,
               body: "<html>private</html>",
               headers: [{"content-type", "text/html"}]
             }}
        end

      with_anonymous_actor(actor, wire, fn ->
        assert {:error, :not_found} = NativeObjectResolver.resolve(viewer, actor.ap_id)
      end)
    end
  end

  test "an actor extension cannot replace its stored resource identity", %{viewer: viewer} do
    actor = model()
    extensions = Map.put(actor.actor_extensions, "id", "https://models.example/unrelated")

    {1, _} =
      Repo.update_all(from(user in User, where: user.id == ^actor.id),
        set: [actor_extensions: extensions]
      )

    without_remote_fetch(fn ->
      assert {:ok, {:resource, resource}} = NativeObjectResolver.resolve(viewer, actor.ap_id)
      assert resource.canonical_url == actor.ap_id
    end)
  end

  defp unaddressed_model do
    actor = model()

    extensions =
      actor.actor_extensions |> Map.delete("to") |> Map.put("summary", "Signed-only biography")

    {1, _} =
      Repo.update_all(from(user in User, where: user.id == ^actor.id),
        set: [actor_extensions: extensions, name: "Signed-only title"]
      )

    Repo.get!(User, actor.id)
  end

  defp public_actor(actor) do
    %{
      "id" => actor.ap_id,
      "type" => "Service",
      "f3di:concreteType" => "3DModel",
      "preferredUsername" => actor.actor_extensions["preferredUsername"],
      "name" => "Anonymous model title"
    }
  end

  defp response(data),
    do:
      {:ok,
       %Tesla.Env{
         status: 200,
         body: Jason.encode!(data),
         headers: [{"content-type", "application/activity+json"}]
       }}

  defp with_anonymous_actor(actor, wire, fun) do
    with_mocks [
      {Pleroma.ATProto.Bridge, [:passthrough], [resolve_url: fn _ -> :not_applicable end]},
      {Pleroma.HTTP.RemoteDocument, [:passthrough],
       [
         get: fn url, headers, options ->
           assert url == actor.ap_id
           assert headers == [{"accept", Pleroma.Constants.activity_json_accept_header()}]
           assert options[:public_only] == true
           assert options[:redirects] == false
           assert options[:follow_redirect] == false
           assert options[:force_redirect] == false
           assert options[:adapter][:max_body] == 2_097_152
           wire
         end
       ]}
    ] do
      fun.()
    end
  end

  defp route do
    %{
      "id" => "https://routes.example/trails/#{Ecto.UUID.generate()}",
      "type" => "Route",
      "name" => "Public trail",
      "gpxUrl" => "https://routes.example/path.gpx",
      "to" => [@public]
    }
  end

  defp model do
    name = Ecto.UUID.generate()

    insert(:user,
      actor_type: "Service",
      actor_extensions: %{
        "f3di:concreteType" => "3DModel",
        "preferredUsername" => name,
        "to" => [@public]
      },
      ap_id: "https://models.example/federation/actors/#{name}",
      nickname: "#{name}@models.example",
      name: "Public model",
      local: false,
      invisible: true
    )
  end

  defp without_remote_fetch(fun) do
    with_mocks [
      {Pleroma.ATProto.Bridge, [:passthrough], [resolve_url: fn _ -> :not_applicable end]},
      {Pleroma.Object.Fetcher, [:passthrough],
       [
         fetch_prefetched_remote_object_from_id: fn _ ->
           flunk("Stored policy triggered a remote fetch")
         end
       ]},
      {Pleroma.HTTP.RemoteDocument, [:passthrough],
       [
         get: fn _, _, _ ->
           flunk("Explicitly addressed stored resources need no public refetch")
         end
       ]}
    ] do
      fun.()
    end
  end
end

# end of native_resource_availability_test.exs
