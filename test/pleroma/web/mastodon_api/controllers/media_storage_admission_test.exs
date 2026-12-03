# Project: Unfathomably media API
# File: media_storage_admission_test.exs
# Purpose: Prove valid multipart requests reach only server-selected storage.
# Responsibilities: Positive upload controls, forged options and scope checks.
# Excludes: Client presigning, real external uploads and production data.

defmodule Pleroma.Web.MastodonAPI.MediaStorageAdmissionTest do
  use Pleroma.Web.ConnCase, async: false

  import Mock
  import Pleroma.Factory

  alias Pleroma.Uploaders.Uploader

  setup do
    clear_config([Pleroma.Upload, :uploader], Pleroma.Uploaders.Local)
    clear_config([Pleroma.Upload, :filters], [])

    user = insert(:user)
    token = insert(:oauth_token, user: user, scopes: ["write:media"])

    upload = %Plug.Upload{
      path: Path.absname("test/fixtures/image.jpg"),
      content_type: "image/jpeg",
      filename: "image.jpg"
    }

    {:ok, user: user, token: token, upload: upload}
  end

  defp request(user, token, route, params) do
    build_conn()
    |> assign(:user, user)
    |> assign(:token, token)
    |> put_req_header("content-type", "multipart/form-data")
    |> post(route, params)
  end

  for {route, status} <- [{"/api/v1/media", 200}, {"/api/v2/media", 202}] do
    test "#{route} accepts valid multipart input and keeps storage selection private", context do
      owner = self()

      with_mock Uploader,
        put_file: fn module, upload ->
          send(owner, {:selected_storage, module})
          {:ok, {:file, upload.path}}
        end do
        conn = request(context.user, context.token, unquote(route), %{"file" => context.upload})
        assert %{"id" => _id} = json_response_and_validate_schema(conn, unquote(status))
        assert_receive {:selected_storage, Pleroma.Uploaders.Local}

        forged = %{
          "file" => context.upload,
          "uploader" => "Pleroma.Uploaders.S3",
          "enable_direct_s3_uploads" => true
        }

        conn = request(context.user, context.token, unquote(route), forged)

        if conn.status in [400, 422] do
          response = json_response(conn, conn.status)
          assert inspect(response) =~ ~r/uploader|enable_direct_s3_uploads/
          refute_receive {:selected_storage, _module}
        else
          assert %{"id" => _id} = json_response_and_validate_schema(conn, unquote(status))
          assert_receive {:selected_storage, Pleroma.Uploaders.Local}
          refute_receive {:selected_storage, Pleroma.Uploaders.S3}
        end
      end
    end
  end

  test "valid multipart data does not bypass write scope", context do
    token = insert(:oauth_token, user: context.user, scopes: ["read:media"])

    with_mock Uploader,
      put_file: fn _module, _upload -> flunk("Unauthorized storage admission") end do
      conn = request(context.user, token, "/api/v1/media", %{"file" => context.upload})
      assert conn.status == 403
    end
  end
end

# end of media_storage_admission_test.exs
