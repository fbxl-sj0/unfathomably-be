# Project: Unfathomably posting preference persistence
# File: posting_defaults_test.exs
# Purpose: Prove private, partial preference updates against actual SQL state.
# Responsibilities: Stale snapshots, false/null values, rollback and safe reads.
# This file does not authenticate requests or modify production data.
defmodule Pleroma.User.PostingDefaultsTest do
  use Pleroma.DataCase, async: true

  import Pleroma.Factory

  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.User.PostingDefaults
  alias Pleroma.Web.CommonAPI.Utils

  defp save(user, params, attrs \\ %{}) do
    PostingDefaults.run(user, params, attrs, fn current, changes ->
      Repo.update(User.update_changeset(current, changes))
    end)
  end

  test "stale snapshots preserve omitted defaults and sibling applications" do
    stale =
      insert(:user, language: "fr", pleroma_settings_store: %{"reader" => %{"theme" => "dark"}})

    assert %User{} =
             save(stale, %{source: %{privacy: "private", sensitive: true, language: "de"}})

    updated = save(stale, %{"source" => %{"sensitive" => false}})
    assert updated.default_scope == "private"
    assert updated.language == "fr"
    assert PostingDefaults.language(updated) == "de"
    refute PostingDefaults.sensitive(updated)
    assert updated.pleroma_settings_store["reader"] == %{"theme" => "dark"}
  end

  test "null language resets only that default" do
    user = insert(:user)
    updated = save(user, %{source: %{sensitive: true, language: "de"}})
    reset = save(updated, %{source: %{language: nil}})
    assert PostingDefaults.language(reset) == nil
    assert PostingDefaults.sensitive(reset)
  end

  test "native default_scope wins when both request forms explicitly supply privacy" do
    user = insert(:user)
    updated = save(user, %{source: %{privacy: "private"}}, %{default_scope: "unlisted"})
    assert updated.default_scope == "unlisted"
  end

  test "a callback failure rolls back preference persistence" do
    user = insert(:user)

    assert :rejected =
             PostingDefaults.run(user, %{source: %{sensitive: true}}, %{}, fn current, attrs ->
               assert {:ok, _} = Repo.update(User.update_changeset(current, attrs))
               {:error, :rejected}
             end)

    refute PostingDefaults.sensitive(Repo.get!(User, user.id))
  end

  test "malformed app settings do not become trusted posting defaults" do
    user =
      insert(:user,
        pleroma_settings_store: %{
          "unfathomably_post_defaults" => %{"sensitive" => "true", "language" => "de\n"}
        }
      )

    refute PostingDefaults.sensitive(user)
    assert PostingDefaults.language(user) == nil
  end

  test "regional language reduction validates the complete token" do
    assert Utils.get_valid_language("EN-us") == "en"
    assert Utils.get_valid_language("pt_BR") == "pt"
    assert Utils.get_valid_language("en-US\n") == nil
    assert Utils.get_valid_language("en_<script>") == nil
  end
end

# end of posting_defaults_test.exs
