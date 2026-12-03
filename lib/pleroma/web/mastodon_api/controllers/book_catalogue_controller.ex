# Unfathomably BE: book_catalogue_controller.ex
# Expose cached book catalogue discovery under the normal search permissions.
# This controller does not fetch remote books or create catalogue records.

defmodule Pleroma.Web.MastodonAPI.BookCatalogueController do
  use Pleroma.Web, :controller

  alias Pleroma.Web.ActivityPub.BookCatalogueDiscovery
  alias Pleroma.Web.Plugs.OAuthScopesPlug
  alias Pleroma.Web.Plugs.RateLimiter

  plug(OAuthScopesPlug, %{scopes: ["read:search"]})
  plug(RateLimiter, name: :federated_target_search)

  def index(conn, params) do
    case BookCatalogueDiscovery.search(params, conn.assigns[:user]) do
      {:ok, result} -> json(conn, result)
      {:error, message} -> conn |> put_status(:bad_request) |> json(%{error: message})
    end
  end
end

# end of book_catalogue_controller.ex
