# Unfathomably application settings coherence tests
# File: settings_coherence_test.exs
# Purpose: protect authoritative reads, stale-caller patches and no-op writes.
# Responsibilities: exercise database and HTTP behavior without production data.
# This file does not claim multi-node or concurrent transaction qualification.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.PleromaAPI.SettingsCoherenceTest do
  use Pleroma.Web.ConnCase

  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.User.ApplicationSettings

  import Pleroma.Factory

  setup do
    oauth_access(["read:accounts", "write:accounts"])
  end

  test "successive patches from one stale caller preserve all applications", %{user: user} do
    assert {:ok, %{"theme" => "dark"}} =
             ApplicationSettings.update(user, "reader", %{"theme" => "dark"})

    assert {:ok, %{"volume" => 5}} =
             ApplicationSettings.update(user, "player", %{"volume" => 5})

    assert {:ok, %{"theme" => "dark", "size" => 14}} =
             ApplicationSettings.update(user, "reader", %{"size" => 14})

    assert Repo.get!(User, user.id).pleroma_settings_store == %{
             "reader" => %{"theme" => "dark", "size" => 14},
             "player" => %{"volume" => 5}
           }
  end

  test "GET reads persisted settings even when the cached user is stale", %{
    conn: conn,
    user: user
  } do
    User.get_cached_by_id(user.id)

    user
    |> Ecto.Changeset.change(pleroma_settings_store: %{"reader" => %{"theme" => "dark"}})
    |> Repo.update!()

    assert conn
           |> get("/api/v1/pleroma/settings/reader")
           |> json_response_and_validate_schema(:ok) == %{"theme" => "dark"}
  end

  test "nested deletion keeps sibling keys and sibling applications", %{user: user} do
    assert {:ok, _} =
             ApplicationSettings.update(user, "reader", %{
               "nested" => %{"first" => 1, "second" => 2},
               "keep" => true
             })

    assert {:ok, _} = ApplicationSettings.update(user, "player", %{"volume" => 5})

    assert {:ok, %{"nested" => %{"second" => 2, "third" => 3}, "keep" => true}} =
             ApplicationSettings.update(user, "reader", %{
               "nested" => %{"first" => nil, "third" => 3},
               "absent" => nil
             })

    assert {:ok, %{"volume" => 5}} = ApplicationSettings.fetch(user, "player")
  end

  test "consecutive API patches are visible through the read endpoint", %{conn: conn} do
    request = fn app, patch ->
      conn
      |> put_req_header("content-type", "application/json")
      |> patch("/api/v1/pleroma/settings/#{app}", patch)
      |> json_response_and_validate_schema(:ok)
    end

    assert request.("reader", %{"theme" => "dark"}) == %{"theme" => "dark"}
    assert request.("player", %{"volume" => 5}) == %{"volume" => 5}
    assert request.("reader", %{"size" => 14}) == %{"theme" => "dark", "size" => 14}

    assert conn
           |> get("/api/v1/pleroma/settings/reader")
           |> json_response_and_validate_schema(:ok) == %{"theme" => "dark", "size" => 14}
  end

  test "an unchanged patch does not issue a user UPDATE", %{user: user} do
    assert {:ok, _} = ApplicationSettings.update(user, "reader", %{"theme" => "dark"})

    handler = {__MODULE__, make_ref()}
    event = (Repo.config()[:telemetry_prefix] || [:pleroma, :repo]) ++ [:query]

    :ok =
      :telemetry.attach(
        handler,
        event,
        fn _event, _measurements, metadata, pid ->
          if Regex.match?(~r/^UPDATE\s+"users"/i, metadata.query) do
            send(pid, {:settings_user_update, metadata.query})
          end
        end,
        self()
      )

    on_exit(fn -> :telemetry.detach(handler) end)

    assert {:ok, %{"theme" => "dark"}} =
             ApplicationSettings.update(user, "reader", %{"theme" => "dark", "absent" => nil})

    refute_receive {:settings_user_update, _query}
  end

  test "a missing user returns ordinary not-found results" do
    user = insert(:user)
    Repo.delete!(user)

    assert {:error, :not_found} = ApplicationSettings.fetch(user, "reader")
    assert {:error, :not_found} = ApplicationSettings.update(user, "reader", %{})
  end
end

# end of settings_coherence_test.exs
