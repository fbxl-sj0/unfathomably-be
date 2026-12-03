# Unfathomably BE
# File: provider_failure_boundary_test.exs
# Keep external authentication failures out of browser and server diagnostics.
# Owns native callback regressions, not provider HTTP clients or live logins.

defmodule Pleroma.Web.OAuth.ProviderFailureBoundaryTest do
  use Pleroma.Web.ConnCase, async: false

  alias Pleroma.Web.OAuth.OAuthController

  import ExUnit.CaptureLog
  import Pleroma.Factory

  @secret_marker "DO-NOT-EXPOSE-OAUTH-PROVIDER-CREDENTIAL"

  setup %{conn: conn} do
    Gettext.put_locale(Pleroma.Web.Gettext, "en")
    conn = conn |> Plug.Test.init_test_session(%{}) |> Phoenix.Controller.fetch_flash()
    %{conn: conn}
  end

  for {name, failure} <- [
        {"raw provider message", %{errors: [%{message: @secret_marker}]}},
        {"structured provider message", %{errors: [%{message: %{secret: @secret_marker}}]}},
        {"non-list errors", %{errors: @secret_marker}},
        {"null errors", %{errors: nil}},
        {"missing errors", %{}},
        {"null failure", nil}
      ] do
    @failure failure
    test "contains #{name}", %{conn: conn} do
      conn = assign(conn, :ueberauth_failure, @failure)
      parent = self()

      log =
        capture_log(fn ->
          send(parent, {:callback, OAuthController.callback(conn, %{})})
        end)

      assert_receive {:callback, response}
      assert response.status == 302
      assert get_resp_header(response, "location") == ["/"]

      assert response.assigns.flash["error"] ==
               "Failed to authenticate with the external provider."

      assert log =~ "OAuth provider authentication failed: provider_rejected"
      refute log =~ @secret_marker
      refute inspect(response.assigns.flash) =~ @secret_marker
    end
  end

  test "retains a registered callback URI", %{conn: conn} do
    app = insert(:oauth_app, redirect_uris: "https://client.example/callback")
    conn = assign(conn, :ueberauth_failure, %{errors: [%{message: @secret_marker}]})

    response =
      OAuthController.callback(conn, %{
        "client_id" => app.client_id,
        "redirect_uri" => "https://client.example/callback"
      })

    assert get_resp_header(response, "location") == ["https://client.example/callback"]
    refute inspect(response.assigns.flash) =~ @secret_marker
  end

  test "does not let a failed provider authorize an arbitrary redirect", %{conn: conn} do
    app = insert(:oauth_app, redirect_uris: "https://client.example/callback")
    conn = assign(conn, :ueberauth_failure, %{errors: [%{message: @secret_marker}]})

    response =
      OAuthController.callback(conn, %{
        "client_id" => app.client_id,
        "redirect_uri" => "https://other.example/steal"
      })

    assert get_resp_header(response, "location") == ["/"]
    refute inspect(response.assigns.flash) =~ @secret_marker
  end
end

# end of provider_failure_boundary_test.exs
