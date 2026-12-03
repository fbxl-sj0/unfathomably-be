# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.MastodonAPI.InstanceControllerTest do
  # ConnCase boots the application caches used by the controller path.
  use Pleroma.Web.ConnCase

  import Mock

  alias Pleroma.Rule
  alias Pleroma.User
  import Pleroma.Factory

  test "get instance information", %{conn: conn} do
    clear_config([:auth, :oauth_consumer_strategies], [])

    conn = get(conn, "/api/v1/instance")
    assert result = json_response_and_validate_schema(conn, 200)

    email = Pleroma.Config.get([:instance, :email])
    thumbnail = Pleroma.Web.Endpoint.url() <> Pleroma.Config.get([:instance, :instance_thumbnail])
    background = Pleroma.Web.Endpoint.url() <> Pleroma.Config.get([:instance, :background_image])
    favicon = Pleroma.Web.Endpoint.url() <> Pleroma.Config.get([:instance, :favicon])

    # Note: not checking for "max_toot_chars" since it's optional
    assert %{
             "uri" => _,
             "title" => _,
             "description" => _,
             "short_description" => _,
             "version" => _,
             "email" => from_config_email,
             "urls" => %{
               "streaming_api" => _
             },
             "stats" => _,
             "thumbnail" => from_config_thumbnail,
             "languages" => _,
             "registrations" => _,
             "approval_required" => _,
             "poll_limits" => _,
             "upload_limit" => _,
             "avatar_upload_limit" => _,
             "background_upload_limit" => _,
             "banner_upload_limit" => _,
             "background_image" => from_config_background,
             "description_limit" => _,
             "rules" => _,
             "pleroma" => %{
               "favicon" => from_config_favicon
             }
           } = result

    assert result["version"] =~ "unfathomably-be"
    assert result["pleroma"]["metadata"]["account_activation_required"] != nil
    assert result["pleroma"]["metadata"]["features"]
    assert "search_relationship_filters" in result["pleroma"]["metadata"]["features"]
    assert result["pleroma"]["metadata"]["federation"]
    assert result["pleroma"]["metadata"]["fields_limits"]
    assert result["pleroma"]["vapid_public_key"]
    assert result["pleroma"]["stats"]["mau"] == 0
    assert result["pleroma"]["oauth_consumer_strategies"] == []
    assert result["soapbox"]["version"] =~ "."

    assert email == from_config_email
    assert thumbnail == from_config_thumbnail
    assert background == from_config_background
    assert favicon == from_config_favicon
  end

  test "advertises anonymous timeline capabilities from the effective access policy", %{
    conn: conn
  } do
    clear_config([:restrict_unauthenticated, :timelines, :local], false)
    clear_config([:restrict_unauthenticated, :timelines, :federated], false)

    features =
      conn
      |> get("/api/v1/instance")
      |> json_response_and_validate_schema(200)
      |> get_in(["pleroma", "metadata", "features"])

    assert "anonymous_public_timeline" in features
    assert "anonymous_local_timeline" in features
    assert "anonymous_public_streaming" in features
    assert "anonymous_local_streaming" in features

    Pleroma.Config.put([:restrict_unauthenticated, :timelines, :local], true)
    Pleroma.Config.put([:restrict_unauthenticated, :timelines, :federated], true)

    features =
      build_conn()
      |> get("/api/v1/instance")
      |> json_response_and_validate_schema(200)
      |> get_in(["pleroma", "metadata", "features"])

    refute "anonymous_public_timeline" in features
    refute "anonymous_local_timeline" in features
    refute "anonymous_public_streaming" in features
    refute "anonymous_local_streaming" in features
  end

  test "get instance information preserves absolute configured background URLs", %{conn: conn} do
    background = "https://cdn.example.test/static/background.png"
    clear_config([:instance, :background_image], background)

    conn = get(conn, "/api/v1/instance")
    assert %{"background_image" => ^background} = json_response_and_validate_schema(conn, 200)

    conn = get(build_conn(), "/api/v2/instance")

    assert %{
             "pleroma" => %{
               "metadata" => %{"background_image" => ^background}
             }
           } = json_response_and_validate_schema(conn, 200)
  end

  test "get instance information tolerates missing VAPID configuration", %{conn: conn} do
    original_config = Application.get_env(:web_push_encryption, :vapid_details)

    on_exit(fn ->
      if is_nil(original_config) do
        Application.delete_env(:web_push_encryption, :vapid_details)
      else
        Application.put_env(:web_push_encryption, :vapid_details, original_config)
      end
    end)

    Application.delete_env(:web_push_encryption, :vapid_details)

    conn = get(conn, "/api/v1/instance")
    result = json_response(conn, 200)

    assert is_nil(result["pleroma"]["vapid_public_key"])

    conn = get(build_conn(), "/api/v2/instance")
    result = json_response(conn, 200)

    assert is_nil(result["configuration"]["vapid"]["public_key"])
  end

  test "get instance stats", %{conn: conn} do
    user = insert(:user, %{local: true})

    user2 = insert(:user, %{local: true})
    {:ok, _user2} = User.set_activation(user2, false)

    insert(:user, %{local: false, nickname: "u@peer1.com"})
    insert(:user, %{local: false, nickname: "u@peer2.com"})

    {:ok, _} = Pleroma.Web.CommonAPI.post(user, %{status: "cofe"})

    Pleroma.Stats.force_update()

    conn = get(conn, "/api/v1/instance")

    assert result = json_response_and_validate_schema(conn, 200)

    stats = result["stats"]

    assert stats
    assert stats["user_count"] == 1
    assert stats["status_count"] == 1
    assert stats["domain_count"] == 2
  end

  test "get peers", %{conn: conn} do
    insert(:user, %{local: false, nickname: "u@peer1.com"})
    insert(:user, %{local: false, nickname: "u@peer2.com"})

    Pleroma.Stats.force_update()

    conn = get(conn, "/api/v1/instance/peers")

    assert result = json_response_and_validate_schema(conn, 200)

    assert ["peer1.com", "peer2.com"] == Enum.sort(result)
  end

  test "get instance rules", %{conn: conn} do
    Rule.create(%{text: "Example rule"})
    Rule.create(%{text: "Second rule"})
    Rule.create(%{text: "Third rule"})

    conn = get(conn, "/api/v1/instance")

    assert result = json_response_and_validate_schema(conn, 200)

    rules = result["rules"]

    assert length(rules) == 3
  end

  test "get instance extended description", %{conn: conn} do
    clear_config([:instance, :description], "<p>Longer instance description</p>")

    conn = get(conn, "/api/v1/instance/extended_description")

    assert %{
             "content" => "<p>Longer instance description</p>",
             "updated_at" => updated_at
           } = json_response_and_validate_schema(conn, 200)

    assert {:ok, _, _} = DateTime.from_iso8601(updated_at)
  end

  test "get instance configuration", %{conn: conn} do
    clear_config([:instance, :limit], 476)

    conn = get(conn, "/api/v1/instance")

    assert result = json_response_and_validate_schema(conn, 200)

    assert result["configuration"]["statuses"]["max_characters"] == 476
  end

  test "get oauth_consumer_strategies", %{conn: conn} do
    clear_config([:auth, :oauth_consumer_strategies], ["keycloak"])

    conn = get(conn, "/api/v1/instance")

    assert result = json_response_and_validate_schema(conn, 200)

    assert result["pleroma"]["oauth_consumer_strategies"] == ["keycloak"]
  end

  test "get instance contact information", %{conn: conn} do
    user = insert(:user, %{local: true})

    clear_config([:instance, :contact_username], user.nickname)

    conn = get(conn, "/api/v1/instance")

    assert result = json_response_and_validate_schema(conn, 200)

    assert result["contact_account"]["id"] == user.id
  end

  test "get instance information v2", %{conn: conn} do
    result =
      conn
      |> get("/api/v2/instance")
      |> json_response_and_validate_schema(200)

    assert result["configuration"]["vapid"]["public_key"] ==
             Keyword.get(Pleroma.Web.Push.vapid_config(), :public_key)

    assert result["configuration"]["urls"]["streaming"] ==
             Pleroma.Web.Endpoint.websocket_url()

    assert result["urls"] == %{
             "about" => Pleroma.Web.Endpoint.url() <> "/about",
             "privacy_policy" => nil,
             "status" => Pleroma.Config.get([:instance, :status_page]),
             "streaming" => Pleroma.Web.Endpoint.websocket_url(),
             "terms_of_service" => Pleroma.Web.Endpoint.url() <> "/static/terms-of-service.html"
           }
  end

  describe "instance domain blocks" do
    setup do
      clear_config([:mrf_simple, :reject], [{"fediverse.pl", "uses Soapbox"}])
    end

    test "get instance domain blocks", %{conn: conn} do
      conn = get(conn, "/api/v1/instance/domain_blocks")

      assert [
               %{
                 "comment" => "uses Soapbox",
                 "digest" => "55e3f44aefe7eb022d3b1daaf7396cabf7f181bf6093c8ea841e30c9fc7d8226",
                 "domain" => "fediverse.pl",
                 "severity" => "suspend"
               }
             ] == json_response_and_validate_schema(conn, 200)
    end

    test "returns empty array if mrf transparency is disabled", %{conn: conn} do
      clear_config([:mrf, :transparency], false)

      conn = get(conn, "/api/v1/instance/domain_blocks")

      assert [] == json_response_and_validate_schema(conn, 200)
    end
  end

  test "instance languages", %{conn: conn} do
    assert %{"languages" => ["en"]} =
             conn
             |> get("/api/v1/instance")
             |> json_response_and_validate_schema(200)

    clear_config([:instance, :languages], ["aa", "bb"])

    assert %{"languages" => ["aa", "bb"]} =
             conn
             |> get("/api/v1/instance")
             |> json_response_and_validate_schema(200)
  end

  test "translation languages matrix", %{conn: conn} do
    clear_config([Pleroma.Language.Translation, :provider], TranslationMock)

    assert %{"en" => ["pl"], "pl" => ["en"]} =
             conn
             |> get("/api/v1/instance/translation_languages")
             |> json_response_and_validate_schema(200)
  end

  test "instance metadata does not fetch OpenTranslate source languages", %{conn: conn} do
    clear_config(
      [Pleroma.Language.Translation, :provider],
      Pleroma.Language.Translation.Opentranslate
    )

    clear_config(
      [Pleroma.Language.Translation.Opentranslate, :base_url],
      "http://opentranslate.example:5000"
    )

    with_mock Pleroma.HTTP,
      get: fn _url, _headers, _options ->
        flunk("instance metadata must not fetch OpenTranslate languages")
      end do
      for path <- ["/api/v1/instance", "/api/v2/instance"] do
        translation =
          conn
          |> get(path)
          |> json_response_and_validate_schema(200)
          |> get_in(["pleroma", "metadata", "translation"])

        assert translation["source_languages"] == nil
        assert translation["target_languages"] == ["en"]
      end
    end
  end

  test "restrict_unauthenticated", %{conn: conn} do
    result =
      conn
      |> get("/api/v1/instance")
      |> json_response_and_validate_schema(200)

    assert result["pleroma"]["metadata"]["restrict_unauthenticated"]["timelines"]["local"] ==
             false
  end
end
