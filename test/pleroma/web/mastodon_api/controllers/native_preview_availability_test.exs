# Unfathomably native preview admission
# File: native_preview_availability_test.exs
# Purpose: Exercise current parent policy through model and route HTTP APIs.
# Owns private fixtures and bounded mocked remote responses, not live federation.
# Does not publish posts, follow peers or claim remote-server availability.

defmodule Pleroma.Web.MastodonAPI.NativePreviewAvailabilityTest do
  use Pleroma.Web.ConnCase, async: false

  import Ecto.Query
  import Mock
  import Pleroma.Factory

  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User

  @public "https://www.w3.org/ns/activitystreams#Public"
  @model_url "https://models.example/models/preview-model"
  @gpx_url "https://routes.example/preview.gpx"
  @gpx ~s(<gpx><trk><trkseg><trkpt lat="0" lon="0"/><trkpt lat="1" lon="2"/></trkseg></trk></gpx>)
  @html ~s(<div class="preview-card"><a href="/models/preview-model/model_files/part">Open</a><code>part.stl</code></div>)

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    :ok
  end

  describe "model preview" do
    setup do: oauth_access(["read:search"])

    test "a public current model reaches only the bounded anonymous page fetch", %{conn: conn} do
      model()

      with_mock Pleroma.HTTP, [:passthrough],
        get: fn @model_url, headers, options ->
          assert headers == [{"accept", "text/html, application/xhtml+xml;q=0.9"}]
          assert options[:public_only] == true
          assert options[:redirect_middleware] == nil
          assert options[:adapter][:follow_redirect] == false
          assert options[:adapter][:force_redirect] == false
          assert options[:adapter][:max_body] == 1_048_576
          {:ok, %Tesla.Env{status: 200, body: @html, headers: [{"content-type", "text/html"}]}}
        end do
        result = conn |> get(model_path(), %{"q" => @model_url}) |> json_response(200)
        assert result["available"] == true
        assert result["url"] == @model_url <> "/model_files/part.stl"
      end
    end

    for policy <- [:missing, :private, :blind, :deactivated] do
      test "#{policy} model parents cannot trigger a preview fetch", %{conn: conn} do
        if unquote(policy) != :missing do
          actor = model()

          changes =
            case unquote(policy) do
              :private ->
                [
                  actor_extensions:
                    Map.put(actor.actor_extensions, "to", ["https://models.example/followers"])
                ]

              :blind ->
                [
                  actor_extensions:
                    Map.put(actor.actor_extensions, "bcc", ["https://models.example/reader"])
                ]

              :deactivated ->
                [is_active: false]
            end

          {1, _} = Repo.update_all(from(user in User, where: user.id == ^actor.id), set: changes)
        end

        without_fetch(fn ->
          conn |> get(model_path(), %{"q" => @model_url}) |> json_response(404)
        end)
      end
    end

    test "a redirect cannot become public preview authority", %{conn: conn} do
      model()

      with_mock Pleroma.HTTP, [:passthrough],
        get: fn @model_url, _, options ->
          assert options[:redirect_middleware] == nil
          assert options[:adapter][:follow_redirect] == false

          {:ok,
           %Tesla.Env{status: 302, headers: [{"location", "https://models.example/private"}]}}
        end do
        result = conn |> get(model_path(), %{"q" => @model_url}) |> json_response(200)
        assert result == %{"available" => false, "reason" => "unavailable"}
      end
    end

    test "missing search scope cannot reach model fetching", %{user: user} do
      token = insert(:oauth_token, user: user, scopes: ["read:statuses"])
      conn = build_conn() |> assign(:user, user) |> assign(:token, token)

      without_fetch(fn ->
        conn |> get(model_path(), %{"q" => @model_url}) |> json_response(403)
      end)
    end
  end

  describe "route preview" do
    test "an anonymous reader can preview a public stored route", %{conn: conn} do
      {activity, _object} = route([@public])

      with_mock Pleroma.HTTP, [:passthrough],
        get: fn @gpx_url, _, options ->
          assert options[:public_only] == true
          assert options[:adapter][:max_body] == 2_097_152

          {:ok,
           %Tesla.Env{status: 200, body: @gpx, headers: [{"content-type", "application/gpx+xml"}]}}
        end do
        result = conn |> get(route_path(activity.id)) |> json_response(200)
        assert result["available"] == true
        assert result["point_count"] == 2
        assert result["path"] == [[0.0, 0.0], [1.0, 2.0]]
      end
    end

    for scope <- ["read:statuses", "read"] do
      test "a #{scope} token can read geometry addressed to its reader", %{conn: conn} do
        reader = insert(:user)
        token = insert(:oauth_token, user: reader, scopes: [unquote(scope)])
        {activity, _object} = route([reader.ap_id])
        conn = conn |> assign(:user, reader) |> assign(:token, token)

        with_route_fetch(fn ->
          result = conn |> get(route_path(activity.id)) |> json_response(200)
          assert result["available"] == true
          assert result["point_count"] == 2
        end)
      end
    end

    test "an unrelated token scope cannot expose its reader's private route", %{conn: conn} do
      reader = insert(:user)
      token = insert(:oauth_token, user: reader, scopes: ["read:search"])
      {activity, _object} = route([reader.ap_id])
      conn = conn |> assign(:user, reader) |> assign(:token, token)
      without_fetch(fn -> conn |> get(route_path(activity.id)) |> json_response(404) end)
    end

    test "an unrelated token can still read a route that is public anonymously", %{conn: conn} do
      reader = insert(:user)
      token = insert(:oauth_token, user: reader, scopes: ["read:search"])
      {activity, _object} = route([@public])
      conn = conn |> assign(:user, reader) |> assign(:token, token)

      with_route_fetch(fn ->
        result = conn |> get(route_path(activity.id)) |> json_response(200)
        assert result["available"] == true
      end)
    end

    test "a private route cannot trigger anonymous GPX fetching", %{conn: conn} do
      {activity, _object} = route(["https://routes.example/private-reader"])
      without_fetch(fn -> conn |> get(route_path(activity.id)) |> json_response(404) end)
    end

    test "a retained tombstone cannot trigger GPX fetching", %{conn: conn} do
      {activity, object} = route([@public])
      data = Map.put(object.data, "type", "Tombstone")

      {1, _} =
        Repo.update_all(from(row in Object, where: row.id == ^object.id), set: [data: data])

      without_fetch(fn -> conn |> get(route_path(activity.id)) |> json_response(404) end)
    end

    test "a missing or malformed parent cannot trigger GPX fetching", %{conn: conn} do
      without_fetch(fn ->
        for id <- ["undefined", "not-a-status", FlakeId.get()] do
          conn |> recycle() |> get(route_path(id)) |> json_response(404)
        end
      end)
    end
  end

  defp model do
    insert(:user,
      actor_type: "Service",
      actor_extensions: %{
        "f3di:concreteType" => "3DModel",
        "preferredUsername" => "preview-model",
        "to" => [@public]
      },
      ap_id: "https://models.example/federation/actors/preview-model",
      nickname: "preview-model@models.example",
      local: false,
      invisible: true
    )
  end

  defp route(recipients) do
    note =
      insert(:note,
        data: %{"type" => "Route", "to" => recipients, "cc" => [], "gpxUrl" => @gpx_url}
      )

    {insert(:note_activity, note: note), note}
  end

  defp with_route_fetch(fun) do
    with_mock Pleroma.HTTP, [:passthrough],
      get: fn @gpx_url, _, options ->
        assert options[:public_only] == true

        {:ok,
         %Tesla.Env{status: 200, body: @gpx, headers: [{"content-type", "application/gpx+xml"}]}}
      end do
      fun.()
    end
  end

  defp without_fetch(fun) do
    with_mock Pleroma.HTTP, [:passthrough],
      get: fn _, _, _ -> flunk("Unavailable parent triggered a remote fetch") end do
      fun.()
    end
  end

  defp model_path, do: "/api/v1/discovery/native-objects/model-preview"
  defp route_path(id), do: "/api/v1/discovery/native-objects/#{id}/route-preview"
end

# end of native_preview_availability_test.exs
