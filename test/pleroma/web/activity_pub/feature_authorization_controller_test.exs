# Project: Unfathomably ActivityPub authorization
# File: feature_authorization_controller_test.exs
# Purpose: Protect portable feature grants and immediate consent withdrawal.
# Responsibilities: Real HTTP rendering, inline vocabulary and bounded route IDs.
# This file does not contact peers, create production data or bypass signatures.

defmodule Pleroma.Web.ActivityPub.FeatureAuthorizationControllerTest do
  use Pleroma.Web.ConnCase, async: true

  import Pleroma.Factory

  alias Pleroma.FeatureAuthorization
  alias Pleroma.Repo
  alias Pleroma.User

  setup do
    featured = insert(:user, is_discoverable: true)

    authorization =
      Repo.insert!(
        FeatureAuthorization.changeset(%FeatureAuthorization{}, %{
          user_id: featured.id,
          requester_actor: "https://remote.example/users/alice",
          collection_uri: "https://remote.example/collections/pack",
          request_ap_id: "https://remote.example/requests/1"
        })
      )

    {:ok, featured: featured, authorization: authorization}
  end

  test "serves an issuer-bound grant with inline FEP vocabulary", %{
    conn: conn,
    featured: featured,
    authorization: authorization
  } do
    response = get(conn, "/feature_authorizations/#{authorization.id}")
    document = json_response(response, 200)

    assert get_resp_header(response, "cache-control") == ["no-store"]
    assert document["attributedTo"] == featured.ap_id
    assert document["interactionTarget"] == featured.ap_id
    assert document["interactingObject"] == authorization.collection_uri

    terms =
      document["@context"]
      |> Enum.filter(&is_map/1)
      |> Enum.reduce(%{}, &Map.merge(&2, &1))

    for type <- ["FeaturedCollection", "FeaturedItem", "FeatureRequest", "FeatureAuthorization"] do
      assert terms[type] == "https://w3id.org/fep/7aa9#" <> type
    end

    for property <- ["topic", "featuredObject", "featureAuthorization", "canFeature"] do
      assert terms[property] == %{
               "@id" => "https://w3id.org/fep/7aa9#" <> property,
               "@type" => "@id"
             }
    end

    # Namespace IRIs identify terms; a remote FEP context fetch is not required.
    refute "https://w3id.org/fep/7aa9" in document["@context"]
  end

  test "withdrawn consent returns an uncacheable not-found response", %{
    conn: conn,
    featured: featured,
    authorization: authorization
  } do
    assert {:ok, _user} =
             featured
             |> Ecto.Changeset.change(is_discoverable: false)
             |> User.update_and_set_cache()

    response = get(conn, "/feature_authorizations/#{authorization.id}")
    assert response.status == 404
    # Error-response hardening adds privacy while retaining the no-store directive.
    assert get_resp_header(response, "cache-control") == ["private, no-store"]
  end

  test "malformed or oversized IDs fail before database encoding", %{conn: conn} do
    for id <- ["undefined", "0", "-1", "9223372036854775808", String.duplicate("9", 80)] do
      response = get(conn, "/feature_authorizations/#{id}")
      assert response.status == 404
      assert get_resp_header(response, "cache-control") == ["private, no-store"]
    end
  end
end

# end of feature_authorization_controller_test.exs
