# Unfathomably provider_input_boundary_test.exs
# Native controller input safety, not remote provider or identity behavior.
defmodule Pleroma.Web.OAuth.ProviderInputBoundaryTest do
  use Pleroma.Web.ConnCase, async: false
  alias Pleroma.Web.OAuth.OAuthController

  setup %{conn: conn} do
    %{conn: conn |> Plug.Test.init_test_session(%{}) |> Phoenix.Controller.fetch_flash()}
  end

  for value <- [[], %{}, 1, true, <<255>>] do
    @value value
    test "malformed callback state #{inspect(value)} fails without a grant", %{conn: conn} do
      result = OAuthController.callback(conn, %{"state" => @value})
      assert result.status == 302
      assert get_resp_header(result, "location") == ["/"]
      assert result.assigns.flash["error"] == "Failed to authenticate with the external provider."
    end
  end

  for {provider, authorization} <- [
        {"../qa", %{}},
        {[], %{}},
        {"qa", []},
        {"qa", %{"scope" => %{}}},
        {"qa", %{"redirect_uri" => []}}
      ] do
    @provider provider
    @authorization authorization
    test "invalid provider preparation #{inspect({provider, authorization})} is a client error",
         %{conn: conn} do
      result =
        OAuthController.prepare_request(conn, %{
          "provider" => @provider,
          "authorization" => @authorization
        })

      assert result.status == 400
    end
  end
end

# end of provider_input_boundary_test.exs
