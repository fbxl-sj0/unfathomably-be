# Project: Unfathomably owned media API
# File: media_owned_bytes_test.exs
# Purpose: Prove real upload ownership and metadata-only updates.
# Responsibilities: Authenticated API calls, immutable bytes and foreign denial.
# This file does not add a file-replacement endpoint or create public posts.

defmodule Pleroma.Web.MastodonAPI.MediaOwnedBytesTest do
  use Pleroma.Web.ConnCase, async: false

  import Ecto.Query
  import Mock
  import Pleroma.Factory

  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Upload
  alias Pleroma.Uploaders.Local
  alias Pleroma.Uploaders.Uploader
  alias Pleroma.UploadStorageFixture, as: Fixture
  alias Pleroma.Web.ActivityPub.ActivityPub

  setup do
    context = Fixture.new()
    clear_config([Upload, :uploader], Local)
    clear_config([Upload, :base_url], nil)
    clear_config([Upload, :filters], [])
    clear_config([Local, :uploads], context.media)
    clear_config([:media_proxy, :enabled], false)
    Map.put(context, :user, insert(:user))
  end

  test "v1 multipart creation persists owned metadata and complete local bytes", context do
    conn = post(connection(context.user), "/api/v1/media", %{"file" => Fixture.upload(context)})
    response = json_response_and_validate_schema(conn, 200)
    object = Object.get_by_id(response["id"])
    assert object.data["actor"] == context.user.ap_id
    assert Fixture.read_stored!(context, object.data) == context.bytes

    refute Repo.exists?(
             from(a in Pleroma.Activity,
               where: fragment("?->>'type' = 'Create'", a.data),
               where: fragment("associated_object_id(?) = ?", a.data, ^object.data["id"])
             )
           )
  end

  test "v2 multipart creation returns a usable immutable attachment rather than a broken URL",
       context do
    conn = post(connection(context.user), "/api/v2/media", %{"file" => Fixture.upload(context)})
    response = json_response_and_validate_schema(conn, 202)
    object = Object.get_by_id(response["id"])
    assert object.data["actor"] == context.user.ap_id
    assert Fixture.read_stored!(context, object.data) == context.bytes
  end

  test "owner description edits change metadata without reuploading or replacing bytes",
       context do
    {:ok, object} = ActivityPub.upload(Fixture.upload(context), actor: context.user.ap_id)

    with_mock Uploader, [:passthrough],
      put_file: fn _module, _upload -> flunk("Metadata edit reached storage") end do
      conn =
        connection(context.user)
        |> put_req_header("content-type", "application/json")
        |> put("/api/v1/media/#{object.id}", %{"description" => "A useful description"})

      assert json_response_and_validate_schema(conn, 200)["description"] == "A useful description"
    end

    stored = Repo.get!(Object, object.id)
    assert stored.data["name"] == "A useful description"
    assert stored.data["url"] == object.data["url"]
    assert Fixture.read_stored!(context, stored.data) == context.bytes
  end

  test "a file field on metadata update cannot overwrite an already owned attachment", context do
    {:ok, object} = ActivityPub.upload(Fixture.upload(context), actor: context.user.ap_id)
    replacement = Path.join(context.root, "replacement.gif")
    File.write!(replacement, Fixture.gif_bytes())
    file = %Plug.Upload{path: replacement, filename: "replacement.gif", content_type: "image/gif"}

    with_mock Uploader, [:passthrough],
      put_file: fn _module, _upload -> flunk("Unsupported replacement reached storage") end do
      conn = put(connection(context.user), "/api/v1/media/#{object.id}", %{"file" => file})
      assert conn.status in [200, 400, 422]
    end

    assert Repo.get!(Object, object.id).data == object.data
    assert Fixture.read_stored!(context, object.data) == context.bytes
  end

  test "a different user cannot edit attachment metadata or bytes", context do
    {:ok, object} = ActivityPub.upload(Fixture.upload(context), actor: context.user.ap_id)
    foreign = insert(:user)

    with_mock Uploader, [:passthrough],
      put_file: fn _module, _upload -> flunk("Foreign update reached storage") end do
      conn =
        connection(foreign)
        |> put_req_header("content-type", "application/json")
        |> put("/api/v1/media/#{object.id}", %{"description" => "Foreign edit"})

      assert conn.status in [400, 403, 404]
    end

    assert Repo.get!(Object, object.id).data == object.data
    assert Fixture.read_stored!(context, object.data) == context.bytes
  end

  defp connection(user) do
    token = insert(:oauth_token, user: user, scopes: ["write:media", "read:media"])

    build_conn()
    |> assign(:user, user)
    |> assign(:token, token)
    |> put_req_header("content-type", "multipart/form-data")
  end
end

# end of media_owned_bytes_test.exs
