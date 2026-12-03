# Project: Unfathomably account preference recovery
# File: account_preferences_recovery_test.exs
# Purpose: Exercise legacy settings and literal names against actual SQL rows.
# Responsibilities: Missing stores, embedded defaults and private account views.
# This file does not contact peers or modify production data.
defmodule Pleroma.User.AccountPreferencesRecoveryTest do
  use Pleroma.DataCase, async: true

  import Ecto.Query
  import Pleroma.Factory

  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.MastodonAPI.AccountView

  test "a legacy null store accepts a profile preference update" do
    user = insert(:user)

    assert {1, _} =
             Repo.update_all(from(u in User, where: u.id == ^user.id),
               set: [pleroma_settings_store: nil]
             )

    legacy = Repo.reload!(user)
    assert legacy.pleroma_settings_store == nil

    own =
      AccountView.render("show.json", %{user: legacy, for: legacy, with_pleroma_settings: true})

    assert own.pleroma.settings_store == %{}

    assert {:ok, updated} =
             legacy
             |> User.update_changeset(%{
               pleroma_settings_store: %{"soapbox_fe" => %{"autoPlayGif" => false}}
             })
             |> Repo.update()

    assert Repo.reload!(updated).pleroma_settings_store == %{
             "soapbox_fe" => %{"autoPlayGif" => false}
           }
  end

  test "profile preference updates preserve sibling applications and explicit false" do
    user = insert(:user, pleroma_settings_store: %{"reader" => %{"private" => true}})

    assert {:ok, updated} =
             user
             |> User.update_changeset(%{
               pleroma_settings_store: %{"soapbox_fe" => %{"autoPlayGif" => false}}
             })
             |> Repo.update()

    assert updated.pleroma_settings_store["reader"] == %{"private" => true}
    assert updated.pleroma_settings_store["soapbox_fe"] == %{"autoPlayGif" => false}
  end

  test "a JSON null notification embed renders defaults without exposing them to others" do
    user = insert(:user)

    query =
      from(u in User,
        where: u.id == ^user.id,
        update: [set: [notification_settings: fragment("'null'::jsonb")]]
      )

    assert {1, _} = Repo.update_all(query, [])
    legacy = Repo.reload!(user)
    assert legacy.notification_settings == nil
    own = AccountView.render("show.json", %{user: legacy, for: legacy})

    assert own.pleroma.notification_settings == %{
             block_from_strangers: false,
             hide_notification_contents: false
           }

    other =
      AccountView.render("show.json", %{
        user: legacy,
        for: insert(:user),
        with_pleroma_settings: true
      })

    refute Map.has_key?(other.pleroma, :notification_settings)
    refute Map.has_key?(other.pleroma, :settings_store)
  end

  for admin <- [false, true] do
    test "private settings are not rendered for a different account, admin=#{admin}" do
      user =
        insert(:user,
          pleroma_settings_store: %{
            "soapbox_fe" => %{"private_note" => "owner only", "autoPlayGif" => false}
          }
        )

      viewer = insert(:user, is_admin: unquote(admin))

      result =
        AccountView.render("show.json", %{user: user, for: viewer, with_pleroma_settings: true})

      refute Map.has_key?(result.pleroma, :settings_store)
    end
  end

  test "owner settings require an explicit request and preserve false values" do
    user = insert(:user, pleroma_settings_store: %{"soapbox_fe" => %{"autoPlayGif" => false}})
    own = AccountView.render("show.json", %{user: user, for: user, with_pleroma_settings: true})
    assert own.pleroma.settings_store == %{"soapbox_fe" => %{"autoPlayGif" => false}}

    refute Map.has_key?(
             AccountView.render("show.json", %{user: user, for: user}).pleroma,
             :settings_store
           )

    refute Map.has_key?(
             AccountView.render("show.json", %{user: user, for: nil, with_pleroma_settings: true}).pleroma,
             :settings_store
           )
  end

  for name <- [
        "Tom & Jerry",
        "literal &amp; text",
        "&lt;script&gt;alert(1)&lt;/script&gt;",
        "<b>literal</b>"
      ] do
    test "profile and Mastodon account rendering preserve #{name}" do
      user = insert(:user)

      assert {:ok, updated} =
               user |> User.update_changeset(%{name: unquote(name)}) |> Repo.update()

      assert Repo.reload!(updated).name == unquote(name)

      assert AccountView.render("show.json", %{user: updated, for: updated}).display_name ==
               unquote(name)
    end
  end
end

# end of account_preferences_recovery_test.exs
