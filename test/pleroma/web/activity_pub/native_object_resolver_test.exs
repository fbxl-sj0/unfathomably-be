# Unfathomably native object resolver tests
# -----------------------------------------
#
# File: native_object_resolver_test.exs
# Purpose: cover visibility at the native URL-resolution boundary.
# Responsibilities: prove bridged posts respect local status visibility and
#   unaddressed resources are displayed only from anonymous public responses.
# This file does not exercise live federation.

defmodule Pleroma.Web.ActivityPub.NativeObjectResolverTest do
  use ExUnit.Case, async: false

  import Mock

  alias Pleroma.Activity
  alias Pleroma.HTTP.RemoteDocument, as: HTTP
  alias Pleroma.Object
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.CustomObject
  alias Pleroma.Web.ActivityPub.MRF
  alias Pleroma.Web.ActivityPub.NativeObjectResolver
  alias Pleroma.Web.ActivityPub.ObjectValidator
  alias Pleroma.Web.ActivityPub.Visibility
  alias Pleroma.Web.Federation.Platform

  @post_url "https://bsky.app/profile/example.bsky.social/post/abc123"
  @route_url "https://routes.example/activitypub/trail/123"

  test "does not return a bridged status hidden from the viewer" do
    viewer = %User{}
    activity = %Activity{}

    with_mocks([
      {Pleroma.ATProto.Bridge, [], [resolve_url: fn @post_url -> {:ok, activity} end]},
      {Visibility, [], [visible_for_user?: fn ^activity, ^viewer -> false end]}
    ]) do
      assert {:error, :not_found} = NativeObjectResolver.resolve(viewer, @post_url)
    end
  end

  test "returns a bridged status visible to the viewer" do
    viewer = %User{}
    activity = %Activity{}

    with_mocks([
      {Pleroma.ATProto.Bridge, [], [resolve_url: fn @post_url -> {:ok, activity} end]},
      {Visibility, [], [visible_for_user?: fn ^activity, ^viewer -> true end]}
    ]) do
      assert {:ok, {:status, ^activity}} = NativeObjectResolver.resolve(viewer, @post_url)
    end
  end

  test "does not expose a cached unaddressed route available only to signed fetches" do
    viewer = %User{}
    data = %{"id" => @route_url, "type" => "Trail", "name" => "Private route"}
    object = %Object{data: data}

    with_mocks([
      {Pleroma.ATProto.Bridge, [], [resolve_url: fn @route_url -> :not_applicable end]},
      {Object, [], [get_by_ap_id: fn @route_url -> object end]},
      {Activity, [], [get_create_by_object_ap_id_with_object: fn @route_url -> nil end]},
      {CustomObject, [],
       [
         presentation: fn _data -> %{type: "Trail", fields: %{family: "routes"}} end,
         direct_resource?: fn _data -> true end
       ]},
      {Platform, [:passthrough],
       [classify: fn _data -> %{family: "routes", platform: "wanderer"} end]},
      {HTTP, [],
       [
         get: fn @route_url, _headers, options ->
           assert Keyword.get(options, :public_only) == true
           {:ok, %Tesla.Env{status: 403}}
         end
       ]}
    ]) do
      assert {:error, :not_found} = NativeObjectResolver.resolve(viewer, @route_url)
    end
  end

  test "uses the anonymous copy of a public unaddressed route" do
    viewer = %User{}
    data = %{"id" => @route_url, "type" => "Trail", "name" => "Public route"}
    object = %Object{data: Map.put(data, "name", "Signed-only details")}

    with_mocks([
      {Pleroma.ATProto.Bridge, [], [resolve_url: fn @route_url -> :not_applicable end]},
      {Object, [], [get_by_ap_id: fn @route_url -> object end]},
      {Activity, [], [get_create_by_object_ap_id_with_object: fn @route_url -> nil end]},
      {CustomObject, [],
       [
         presentation: fn _data -> %{type: "Trail", fields: %{family: "routes"}} end,
         direct_resource?: fn _data -> true end
       ]},
      {Platform, [:passthrough],
       [classify: fn _data -> %{family: "routes", platform: "wanderer"} end]},
      {HTTP, [],
       [
         get: fn @route_url, _headers, options ->
           assert Keyword.get(options, :public_only) == true

           {:ok,
            %Tesla.Env{
              status: 200,
              body: Jason.encode!(data),
              headers: [{"content-type", "application/activity+json"}]
            }}
         end
       ]},
      {ObjectValidator, [], [validate: fn data, _options -> {:ok, data, %{}} end]},
      {MRF, [], [filter: fn data -> {:ok, data} end]}
    ]) do
      assert {:ok, {:resource, resource}} = NativeObjectResolver.resolve(viewer, @route_url)
      assert resource.title == "Public route"
    end
  end
end

# end of native_object_resolver_test.exs
