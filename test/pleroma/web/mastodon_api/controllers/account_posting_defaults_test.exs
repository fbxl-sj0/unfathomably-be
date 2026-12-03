# Project: Unfathomably nested posting preference API
# File: account_posting_defaults_test.exs
# Purpose: Exercise real request casts and defaulted status creation.
# Responsibilities: JSON/form compatibility, private rendering and explicit overrides.
# This file does not create production posts or exercise email preferences.
defmodule Pleroma.Web.MastodonAPI.AccountPostingDefaultsTest do
  use Pleroma.Web.ConnCase, async: true
  use Oban.Testing, repo: Pleroma.Repo

  import Pleroma.Factory

  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.MastodonAPI.StatusView
  alias Pleroma.Workers.ProfileUpdateWorker

  setup %{conn: conn} do
    user = insert(:user, language: "fr")
    token = insert(:oauth_token, user: user, scopes: ["read:accounts", "write:accounts"])
    %{user: user, conn: conn |> assign(:user, user) |> assign(:token, token)}
  end

  test "JSON preferences round trip without replacing email language", %{conn: conn, user: user} do
    response =
      conn
      |> put_req_header("content-type", "application/json")
      |> patch("/api/v1/accounts/update_credentials", %{
        source: %{privacy: "private", sensitive: true, language: "de"}
      })
      |> json_response_and_validate_schema(200)

    assert response["source"]["privacy"] == "private"
    assert response["source"]["sensitive"] == true
    assert response["source"]["language"] == "de"
    assert Repo.get!(User, user.id).language == "fr"
    refute_enqueued(worker: ProfileUpdateWorker)
  end

  test "form false survives casting and an omitted language survives a stale caller", %{
    conn: conn,
    user: user
  } do
    conn
    |> put_req_header("content-type", "application/json")
    |> patch("/api/v1/accounts/update_credentials", %{source: %{sensitive: true, language: "de"}})
    |> json_response_and_validate_schema(200)

    response =
      conn
      |> put_req_header("content-type", "application/x-www-form-urlencoded")
      |> patch("/api/v1/accounts/update_credentials", %{"source" => %{"sensitive" => "false"}})
      |> json_response_and_validate_schema(200)

    assert response["source"]["sensitive"] == false
    assert response["source"]["language"] == "de"
    assert Repo.get!(User, user.id).language == "fr"
  end

  test "null posting language clears automatic-language preference", %{conn: conn} do
    conn
    |> put_req_header("content-type", "application/json")
    |> patch("/api/v1/accounts/update_credentials", %{source: %{language: "de"}})
    |> json_response_and_validate_schema(200)

    response =
      conn
      |> put_req_header("content-type", "application/json")
      |> patch("/api/v1/accounts/update_credentials", %{source: %{language: nil}})
      |> json_response_and_validate_schema(200)

    assert response["source"]["language"] == nil
  end

  test "defaulted posts and explicit overrides use the expected sensitivity and language", %{
    conn: conn,
    user: user
  } do
    conn
    |> put_req_header("content-type", "application/json")
    |> patch("/api/v1/accounts/update_credentials", %{source: %{sensitive: true, language: "de"}})
    |> json_response_and_validate_schema(200)

    current = Repo.get!(User, user.id)
    assert {:ok, activity} = CommonAPI.post(current, %{status: "Private preference fixture"})
    assert Object.normalize(activity, fetch: false).data["sensitive"] == true
    assert StatusView.render("show.json", activity: activity, for: current).language == "de"

    assert {:ok, explicit} =
             CommonAPI.post(current, %{
               status: "Explicit preference fixture",
               sensitive: false,
               language: "en"
             })

    assert Object.normalize(explicit, fetch: false).data["sensitive"] == false
    assert StatusView.render("show.json", activity: explicit, for: current).language == "en"
  end

  test "multipart false and posting language are accepted", %{conn: conn} do
    boundary = "unfathomably-posting-fixture"

    body =
      "--#{boundary}\r\nContent-Disposition: form-data; name=\"source[sensitive]\"\r\n\r\nfalse\r\n" <>
        "--#{boundary}\r\nContent-Disposition: form-data; name=\"source[language]\"\r\n\r\nde\r\n--#{boundary}--\r\n"

    response =
      conn
      |> put_req_header("content-type", "multipart/form-data; boundary=#{boundary}")
      |> patch("/api/v1/accounts/update_credentials", body)
      |> json_response_and_validate_schema(200)

    assert response["source"]["sensitive"] == false
    assert response["source"]["language"] == "de"
  end

  test "invalid language cannot partially save another preference", %{conn: conn, user: user} do
    response =
      conn
      |> put_req_header("content-type", "application/json")
      |> patch("/api/v1/accounts/update_credentials", %{
        source: %{sensitive: true, language: "xyz"}
      })

    assert response.status in [400, 422]
    refute Pleroma.User.PostingDefaults.sensitive(Repo.get!(User, user.id))
    refute_enqueued(worker: ProfileUpdateWorker)
  end

  test "invalid public profile changes roll back the same preference request", %{
    conn: conn,
    user: user
  } do
    response =
      conn
      |> put_req_header("content-type", "application/json")
      |> patch("/api/v1/accounts/update_credentials", %{
        display_name:
          String.duplicate("x", Pleroma.Config.get([:instance, :user_name_length], 100) + 1),
        source: %{sensitive: true}
      })

    assert response.status == 413
    json_response_and_validate_schema(response, 413)
    refute Pleroma.User.PostingDefaults.sensitive(Repo.get!(User, user.id))
  end

  test "another account cannot read private posting defaults", %{conn: conn, user: user} do
    conn
    |> put_req_header("content-type", "application/json")
    |> patch("/api/v1/accounts/update_credentials", %{source: %{sensitive: true, language: "de"}})
    |> json_response_and_validate_schema(200)

    reader = insert(:user)
    token = insert(:oauth_token, user: reader, scopes: ["read:accounts"])

    response =
      conn
      |> assign(:user, reader)
      |> assign(:token, token)
      |> get("/api/v1/accounts/#{user.id}")
      |> json_response_and_validate_schema(200)

    assert response["source"]["sensitive"] == false
    refute Map.has_key?(response["source"], "language")
  end

  test "a public profile edit still schedules federation", %{conn: conn} do
    conn
    |> put_req_header("content-type", "application/json")
    |> patch("/api/v1/accounts/update_credentials", %{
      display_name: "Public profile fixture",
      source: %{language: "de"}
    })
    |> json_response_and_validate_schema(200)

    assert_enqueued(worker: ProfileUpdateWorker)
  end
end

# end of account_posting_defaults_test.exs
