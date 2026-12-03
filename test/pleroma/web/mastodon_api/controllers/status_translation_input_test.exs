# Unfathomably status translation request tests
# File: status_translation_input_test.exs
# Purpose: Exercise controller error paths independently of OpenAPI coercion.
# Responsibilities: Anonymous requests, malformed legacy data, and clean 400s.
# This file does not publish production posts or contact remote providers.

defmodule Pleroma.Web.MastodonAPI.StatusTranslationInputTest do
  use Pleroma.Web.ConnCase

  import Pleroma.Factory

  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.MastodonAPI.StatusController

  setup do
    user = insert(:user)
    {:ok, activity} = CommonAPI.post(user, %{status: "Translation input example"})
    %{user: user, activity: activity}
  end

  test "anonymous requests without a target language return 400", %{
    conn: conn,
    activity: activity
  } do
    clear_config([Pleroma.Language.Translation, :allow_unauthenticated], true)
    request = conn |> assign(:user, nil) |> Map.put(:body_params, %{})
    response = StatusController.translate(request, %{id: activity.id})
    assert json_response(response, 400)["error"] == "Language not specified"
  end

  for {label, value} <- [{"list", []}, {"map", %{}}, {"number", 12}] do
    test "#{label} target values return 400", %{conn: conn, user: user, activity: activity} do
      request =
        conn
        |> assign(:user, user)
        |> Map.put(:body_params, %{lang: unquote(Macro.escape(value))})

      response = StatusController.translate(request, %{id: activity.id})
      assert json_response(response, 400)["error"] == "Language not specified"
    end
  end

  test "empty target languages return 400", %{conn: conn, user: user, activity: activity} do
    request = conn |> assign(:user, user) |> Map.put(:body_params, %{lang: ""})
    response = StatusController.translate(request, %{id: activity.id})
    assert json_response(response, 400)["error"] == "Invalid translation request"
  end

  test "malformed cached object content returns 400", %{
    conn: conn,
    user: user,
    activity: activity
  } do
    object = Object.normalize(activity, fetch: false)
    object |> Ecto.Changeset.change(data: Map.put(object.data, "content", nil)) |> Repo.update!()
    request = conn |> assign(:user, user) |> Map.put(:body_params, %{lang: "fr"})
    response = StatusController.translate(request, %{id: activity.id})
    assert json_response(response, 400)["error"] == "Invalid translation request"
  end
end

# end of status_translation_input_test.exs
