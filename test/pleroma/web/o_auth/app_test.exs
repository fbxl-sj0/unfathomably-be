# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: app_test.exs
# Purpose: Cover Unfathomably OAuth application and callback validation contracts.
# Responsibilities: Check storage bounds, safe redirects, secrets, ownership, and cleanup.
# Does not perform browser navigation or provider authentication.

defmodule Pleroma.Web.OAuth.AppTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Repo
  alias Pleroma.Web.OAuth.App
  import Pleroma.Factory

  test "application inspection omits the client secret but keeps useful identity" do
    app = %App{client_id: "public-client-id", client_secret: "client-secret-sentinel"}
    inspected = inspect(app)

    assert inspected =~ "public-client-id"
    refute inspected =~ "client-secret-sentinel"
  end

  describe "registered text storage boundaries" do
    test "matches text limits to the actual application columns" do
      assert {:ok, %{rows: rows}} =
               Repo.query("""
               SELECT column_name, character_maximum_length
               FROM information_schema.columns
               WHERE table_schema = 'public' AND table_name = 'apps'
                 AND column_name IN ('client_name', 'redirect_uris', 'website')
               ORDER BY column_name
               """)

      assert rows == [["client_name", 255], ["redirect_uris", 255], ["website", 255]]
    end

    test "stores multibyte text at the database character limit without truncation" do
      name = String.duplicate(<<0xC3, 0xA9>>, 255)
      prefix = "https://client.example/"
      callback = prefix <> String.duplicate("a", 255 - String.length(prefix))
      website = prefix <> String.duplicate(<<0xC3, 0xA9>>, 255 - String.length(prefix))

      attrs =
        Map.merge(registration_attrs(), %{
          client_name: name,
          redirect_uris: callback,
          website: website
        })

      assert {:ok, app} = App.create(attrs)
      assert app.client_name == name
      assert app.redirect_uris == callback
      assert app.website == website
      assert Repo.get!(App, app.id).client_name == name
    end

    test "rejects each registered text field above its database character limit" do
      prefix = "https://client.example/"
      uri = prefix <> String.duplicate("a", 256 - String.length(prefix))

      for {field, value} <- [
            client_name: String.duplicate("a", 256),
            redirect_uris: uri,
            website: uri
          ] do
        assert {:error, changeset} = App.create(Map.put(registration_attrs(), field, value))
        assert {_message, metadata} = Keyword.fetch!(changeset.errors, field)
        assert metadata[:validation] == :length
        assert metadata[:count] == 255
      end

      assert Repo.aggregate(App, :count) == 0
    end

    test "counts code points rather than combining grapheme clusters" do
      combining_character = "e" <> <<0xCC, 0x81>>
      overlong = String.duplicate(combining_character, 128)
      assert String.length(overlong) == 128

      assert {:error, changeset} =
               App.create(Map.put(registration_attrs(), :client_name, overlong))

      assert {_message, metadata} = Keyword.fetch!(changeset.errors, :client_name)
      assert metadata[:count] == 255

      boundary = String.duplicate(combining_character, 127) <> "x"
      assert {:ok, app} = App.create(Map.put(registration_attrs(), :client_name, boundary))
      assert app.client_name == boundary
    end

    test "rejects null bytes without creating application credentials" do
      for field <- [:client_name, :redirect_uris, :website] do
        value = "https://client.example/before" <> <<0>> <> "after"
        assert {:error, changeset} = App.create(Map.put(registration_attrs(), field, value))
        assert "must be valid UTF-8 text without null bytes" in errors_on(changeset)[field]
      end

      assert Repo.aggregate(App, :count) == 0
    end

    test "rejects invalid UTF-8 supplied by direct internal callers" do
      for field <- [:client_name, :redirect_uris, :website] do
        attrs = Map.put(registration_attrs(), field, <<0xFF>>)
        changeset = App.register_changeset(%App{}, attrs)
        refute changeset.valid?
        assert "must be valid UTF-8 text without null bytes" in errors_on(changeset)[field]
      end
    end

    test "validates the joined callback array against the storage boundary" do
      callback = "myapp://" <> String.duplicate("a", 119)

      assert {:ok, app} =
               App.create(Map.put(registration_attrs(), :redirect_uris, [callback, callback]))

      assert app.redirect_uris == callback <> "\n" <> callback

      assert {:error, changeset} =
               App.create(
                 Map.put(registration_attrs(), :redirect_uris, [callback <> "a", callback])
               )

      assert {_message, metadata} = Keyword.fetch!(changeset.errors, :redirect_uris)
      assert metadata[:count] == 255
    end

    test "rejects unsafe updates without modifying the existing application" do
      assert {:ok, app} = App.create(registration_attrs())
      prefix = "https://client.example/"
      long_callback = prefix <> String.duplicate("a", 256 - String.length(prefix))

      for {field, value} <- [
            client_name: String.duplicate("a", 256),
            redirect_uris: long_callback,
            website: prefix <> <<0>>
          ] do
        assert {:error, _changeset} = App.update(app.id, %{field => value})
        assert Repo.get!(App, app.id) == %{app | issued_client_secret: nil}
      end
    end

    test "preserves partial scope updates and optional empty websites" do
      assert {:ok, app} = App.create(registration_attrs())
      assert {:ok, updated} = App.update(app.id, %{scopes: ["read", "write"], website: ""})
      assert updated.client_name == app.client_name
      assert updated.redirect_uris == app.redirect_uris
      assert updated.scopes == ["read", "write"]
      assert updated.website == nil
    end
  end

  describe "redirect_uri_allowed?/2" do
    test "rejects callbacks that browsers normalize differently from URI.parse" do
      for character <- Enum.to_list(0..32) ++ [92, 127] do
        uri = "https://app.example" <> <<character>> <> "/callback"

        refute App.safe_redirect_uri?(uri)
        refute App.redirect_uri_allowed?(%App{redirect_uris: uri}, uri)
      end
    end

    test "keeps encoded callback data without decoding it into an authority" do
      uri = "https://app.example/callback?state=one%20two&next=%2F%2Fother.example"

      assert App.safe_redirect_uri?(uri)
      assert App.redirect_uri_allowed?(%App{redirect_uris: uri}, uri)
    end

    test "rejects unsafe callbacks at registration and for legacy registered apps" do
      for uri <- [
            "javascript:alert(1)",
            "DATA:text/html,hello",
            "file:///tmp/token",
            "https://user@example.com/callback",
            "https://",
            "relative/callback"
          ] do
        refute App.changeset(%App{}, %{redirect_uris: uri}).valid?
        refute App.safe_redirect_uri?(uri)
        refute App.redirect_uri_allowed?(%App{redirect_uris: uri}, uri)
      end
    end

    test "keeps native callbacks and the legacy local callback marker" do
      for uri <- ["myapp://callback", "com.example.app:/oauth2redirect", "."] do
        assert App.changeset(%App{}, %{redirect_uris: uri}).valid?
        assert App.safe_redirect_uri?(uri)
        assert App.redirect_uri_allowed?(%App{redirect_uris: uri}, uri)
      end
    end

    test "allows a native app to choose a loopback port without changing its callback" do
      app = %App{redirect_uris: "http://127.0.0.1/callback?source=app"}

      assert App.redirect_uri_allowed?(app, "http://127.0.0.1:54321/callback?source=app")
      refute App.redirect_uri_allowed?(app, "http://127.0.0.1:54321/callback?source=other")
      refute App.redirect_uri_allowed?(app, "http://127.0.0.1:54321/other?source=app")
      refute App.redirect_uri_allowed?(app, "http://127.0.0.1:54321/callback?source=app#x")
      refute App.redirect_uri_allowed?(app, "http://user@127.0.0.1:54321/callback?source=app")

      refute App.redirect_uri_allowed?(
               app,
               "http://127.0.0.1.evil.test:54321/callback?source=app"
             )

      refute App.redirect_uri_allowed?(app, "http://127.0.0.1:65536/callback?source=app")
    end

    test "does not extend the port exception to web or custom-scheme callbacks" do
      app = %App{redirect_uris: "https://app.example/callback\nmyapp://callback"}

      assert App.redirect_uri_allowed?(app, "https://app.example/callback")
      assert App.redirect_uri_allowed?(app, "myapp://callback")
      refute App.redirect_uri_allowed?(app, "https://app.example:54321/callback")
      refute App.redirect_uri_allowed?(app, "myapp://callback?next=x")
    end

    test "supports an IPv6 loopback literal without treating localhost as one" do
      app = %App{redirect_uris: "http://[::1]/callback\nhttp://localhost/callback"}

      assert App.redirect_uri_allowed?(app, "http://[::1]:54321/callback")
      refute App.redirect_uri_allowed?(app, "http://localhost:54321/callback")
    end
  end

  describe "get_or_make/2" do
    test "gets exist app" do
      attrs = %{client_name: "Mastodon-Local", redirect_uris: "."}
      app = insert(:oauth_app, Map.merge(attrs, %{scopes: ["read", "write"]}))
      {:ok, %App{} = exist_app} = App.get_or_make(attrs, [])
      assert exist_app == app
    end

    test "make app" do
      attrs = %{client_name: "Mastodon-Local", redirect_uris: "."}
      {:ok, %App{} = app} = App.get_or_make(attrs, ["write"])
      assert app.scopes == ["write"]
    end

    test "gets exist app and updates scopes" do
      attrs = %{client_name: "Mastodon-Local", redirect_uris: "."}
      app = insert(:oauth_app, Map.merge(attrs, %{scopes: ["read", "write"]}))
      {:ok, %App{} = exist_app} = App.get_or_make(attrs, ["read", "write", "follow", "push"])
      assert exist_app.id == app.id
      assert exist_app.scopes == ["read", "write", "follow", "push"]
    end

    test "has unique client_id" do
      insert(:oauth_app, client_name: "", redirect_uris: "", client_id: "boop")

      error =
        catch_error(insert(:oauth_app, client_name: "", redirect_uris: "", client_id: "boop"))

      assert %Ecto.ConstraintError{} = error
      assert error.constraint == "apps_client_id_index"
      assert error.type == :unique
    end
  end

  test "get_user_apps/1" do
    user = insert(:user)

    apps = [
      insert(:oauth_app, user_id: user.id),
      insert(:oauth_app, user_id: user.id),
      insert(:oauth_app, user_id: user.id)
    ]

    assert Enum.sort(App.get_user_apps(user)) == Enum.sort(apps)
  end

  describe "maybe_update_owner/1" do
    test "assigns an app used by one account to that account" do
      user = insert(:user)
      app = insert(:oauth_app, user_id: nil)
      token = insert(:oauth_token, app: app, user: user)

      assert :ok = App.maybe_update_owner(token)
      assert Repo.get(App, app.id).user_id == user.id
    end

    test "removes the owner when an app is shared by multiple accounts" do
      first_user = insert(:user)
      second_user = insert(:user)
      app = insert(:oauth_app, user_id: nil)
      first_token = insert(:oauth_token, app: app, user: first_user)
      second_token = insert(:oauth_token, app: app, user: second_user)

      assert :ok = App.maybe_update_owner(first_token)
      assert Repo.get(App, app.id).user_id == nil

      assert :ok = App.maybe_update_owner(second_token)
      assert Repo.get(App, app.id).user_id == nil
    end
  end

  test "removes orphaned apps" do
    attrs = %{client_name: "Mastodon-Local", redirect_uris: "."}
    {:ok, %App{} = old_app} = App.get_or_make(attrs, ["write"])

    # backdate the old app so it's within the threshold for being cleaned up
    one_hour_ago = DateTime.add(DateTime.utc_now(), -3600)

    {:ok, _} =
      "UPDATE apps SET inserted_at = $1, updated_at = $1 WHERE id = $2"
      |> Pleroma.Repo.query([one_hour_ago, old_app.id])

    # Create the new app after backdating the old one
    attrs = %{client_name: "PleromaFE", redirect_uris: "."}
    {:ok, %App{} = app} = App.get_or_make(attrs, ["write"])

    App.remove_orphans()

    assert [%{app | issued_client_secret: nil}] == Pleroma.Repo.all(App)
  end

  defp registration_attrs do
    %{
      client_name: "Boundary client",
      redirect_uris: "https://client.example/callback",
      website: "https://client.example/",
      scopes: ["read"]
    }
  end
end

# end of app_test.exs
