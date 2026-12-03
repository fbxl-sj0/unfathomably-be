# Project: Unfathomably upload authorization
# File: media_storage_selection_test.exs
# Purpose: Prove client fields cannot choose an external storage backend.
# Owns authenticated v1/v2 upload and missing-scope negative controls.
# Does not expose presigned uploads or perform network/storage side effects.

defmodule Pleroma.Web.MastodonAPI.MediaStorageSelectionTest do
  use Pleroma.Web.ConnCase, async: false

  import Mock
  import Pleroma.Factory

  alias Pleroma.Upload
  alias Pleroma.Uploaders.Uploader

  @moduletag capture_log: true

  setup do
    clear_config([Upload, :uploader], Pleroma.Uploaders.Local)
    clear_config([Upload, :filters], [])
    :ok
  end

  for {endpoint, success} <- [{"/api/v1/media", 200}, {"/api/v2/media", 202}] do
    test "#{endpoint} cannot select S3 from client form fields", %{conn: conn} do
      owner = self()
      user = insert(:user)
      token = insert(:oauth_token, user: user, scopes: ["write:media"])

      conn =
        conn
        |> assign(:user, user)
        |> assign(:token, token)
        |> put_req_header("content-type", "multipart/form-data")

      form =
        Map.merge(form(), %{
          "uploader" => "Pleroma.Uploaders.S3",
          "enable_direct_s3_uploads" => true
        })

      with_mock Uploader, [:passthrough],
        put_file: fn module, upload ->
          send(owner, {:storage, module})
          {:ok, {:file, upload.path}}
        end do
        response = post(conn, unquote(endpoint), form)

        if response.status in [400, 422] do
          # A strict schema may reject unknown fields before any storage runs.
          assert inspect(json_response(response, response.status)) =~
                   ~r/uploader|enable_direct_s3_uploads/

          refute_receive {:storage, _}
        else
          assert response.status == unquote(success)
          assert_receive {:storage, Pleroma.Uploaders.Local}
          refute_receive {:storage, Pleroma.Uploaders.S3}
        end
      end
    end
  end

  test "missing write scope cannot reach storage", %{conn: conn} do
    user = insert(:user)
    token = insert(:oauth_token, user: user, scopes: ["read:media"])

    conn =
      conn
      |> assign(:user, user)
      |> assign(:token, token)
      |> put_req_header("content-type", "multipart/form-data")

    with_mock Uploader, [:passthrough],
      put_file: fn _, _ -> flunk("unauthorized request reached storage") end do
      response = post(conn, "/api/v1/media", form())
      assert response.status == 403
    end
  end

  defp form do
    %{
      "file" => %Plug.Upload{
        path: Path.absname("test/fixtures/image.jpg"),
        filename: "image.jpg",
        content_type: "image/jpeg"
      }
    }
  end
end

# end of media_storage_selection_test.exs
