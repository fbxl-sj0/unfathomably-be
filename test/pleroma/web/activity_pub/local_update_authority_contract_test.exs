# Project: Unfathomably local ActivityPub mutation authority
# File: local_update_authority_contract_test.exs
# Purpose: Keep read permission and destination shape separate from edit authority.
# Responsibilities: Exercise persisted owners, legacy data, role boundaries and C2S.
# Does not contact remote servers or create production content.

defmodule Pleroma.Web.ActivityPub.LocalUpdateAuthorityContractTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  alias Pleroma.NativeVisibilityContractFixture, as: Fixture
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPubController
  alias Pleroma.Web.ActivityPub.ObjectValidators.UpdateValidator
  alias Pleroma.Web.ActivityPub.Utils
  alias Pleroma.Web.MastodonAPI.StatusView

  @public "https://www.w3.org/ns/activitystreams#Public"
  @family "https://unfathomably.social/ns#family"
  @kind "https://unfathomably.social/ns#kind"

  defp stored(author, overrides \\ %{}) do
    data =
      %{
        "id" => Utils.generate_object_id(),
        "type" => "Note",
        "actor" => author.ap_id,
        "attributedTo" => author.ap_id,
        "to" => [@public],
        "cc" => [],
        "content" => "Private authority fixture"
      }
      |> Map.merge(overrides)

    Repo.insert!(%Object{data: data})
  end

  defp update_message(editor, object, changes \\ %{}) do
    %{
      "id" => Utils.generate_activity_id(),
      "type" => "Update",
      "actor" => editor.ap_id,
      "to" => [@public],
      "cc" => [],
      "object" => Map.merge(object.data, changes)
    }
  end

  defp validate(editor, object, changes \\ %{}) do
    editor
    |> update_message(object, changes)
    |> UpdateValidator.cast_and_validate(local: true)
  end

  test "the current persisted owner can edit its Note" do
    owner = insert(:user)
    assert validate(owner, stored(owner), %{"content" => "edited"}).valid?
  end

  test "a public reader cannot edit another account's object" do
    owner = insert(:user)
    refute validate(insert(:user), stored(owner)).valid?
  end

  test "a moderator read role cannot grant another account's edit ownership" do
    owner = insert(:user)
    refute validate(insert(:user, is_moderator: true), stored(owner)).valid?
  end

  test "an administrator role does not impersonate another object's author" do
    owner = insert(:user)
    refute validate(insert(:user, is_admin: true), stored(owner)).valid?
  end

  test "an actorless and unattributed legacy object grants nobody edit authority" do
    owner = insert(:user)
    object = stored(owner, %{"actor" => nil, "attributedTo" => nil})
    refute validate(insert(:user), object).valid?
  end

  test "a legacy object with an explicit owner attribution remains editable" do
    owner = insert(:user)
    assert validate(owner, stored(owner, %{"actor" => nil})).valid?
  end

  test "an actorless object cannot be claimed by another attributed editor" do
    owner = insert(:user)
    object = stored(owner, %{"actor" => nil})
    refute validate(insert(:user), object).valid?
  end

  test "an unresolved original actor grants no edit ownership" do
    owner = insert(:user)
    object = stored(owner, %{"actor" => "https://unknown.example/actor/" <> Ecto.UUID.generate()})
    refute validate(owner, object).valid?
  end

  test "an owner cannot transfer the embedded actor to someone else" do
    owner = insert(:user)
    other = insert(:user)
    refute validate(owner, stored(owner), %{"actor" => other.ap_id}).valid?
  end

  test "an attributedTo-only incoming object retains its owner" do
    owner = insert(:user)
    object = stored(owner)
    data = update_message(owner, object)
    data = put_in(data["object"], Map.delete(data["object"], "actor"))
    assert UpdateValidator.cast_and_validate(data, local: true).valid?
  end

  test "an embedded incoming actor ID retains the same owner" do
    owner = insert(:user)
    assert validate(owner, stored(owner), %{"actor" => %{"id" => owner.ap_id}}).valid?
  end

  test "a partial owned Update can omit unchanged author fields" do
    owner = insert(:user)
    object = stored(owner)
    data = update_message(owner, object)
    data = Map.put(data, "object", %{"id" => object.data["id"], "content" => "edited"})
    assert UpdateValidator.cast_and_validate(data, local: true).valid?
  end

  test "a disabled database owner overrides an earlier active actor cache" do
    owner = insert(:user)
    object = stored(owner)
    assert %User{is_active: true} = User.get_cached_by_ap_id(owner.ap_id)
    Repo.update!(Ecto.Changeset.change(owner, is_active: false))
    refute validate(owner, object).valid?
  end

  test "a missing actor cannot match missing identity data" do
    owner = insert(:user)
    data = update_message(owner, stored(owner)) |> Map.put("actor", nil)
    refute UpdateValidator.cast_and_validate(data, local: true).valid?
  end

  test "a Tombstone cannot become an editable Note" do
    owner = insert(:user)
    refute validate(owner, stored(owner, %{"type" => "Tombstone"}), %{"type" => "Note"}).valid?
  end

  test "a Note edit cannot bypass native Audio creation requirements" do
    owner = insert(:user)
    refute validate(owner, stored(owner), %{"type" => "Audio"}).valid?
  end

  test "ordinary Note to Question poll conversion remains allowed" do
    owner = insert(:user)
    assert validate(owner, stored(owner), %{"type" => "Question"}).valid?
  end

  test "ordinary Question to Note poll removal remains allowed" do
    owner = insert(:user)
    assert validate(owner, stored(owner, %{"type" => "Question"}), %{"type" => "Note"}).valid?
  end

  test "an Article cannot be recast as a Page through a generic edit" do
    owner = insert(:user)
    refute validate(owner, stored(owner, %{"type" => "Article"}), %{"type" => "Page"}).valid?
  end

  test "a generic edit cannot move a post into another group audience" do
    owner = insert(:user)
    object = stored(owner, %{"audience" => "https://groups.example/one"})
    refute validate(owner, object, %{"audience" => "https://groups.example/two"}).valid?
  end

  test "an inline ID for the same group audience is not a destination move" do
    owner = insert(:user)
    audience = "https://groups.example/one"
    object = stored(owner, %{"audience" => audience})
    assert validate(owner, object, %{"audience" => %{"id" => audience}}).valid?
  end

  test "a generic Audio edit cannot move an object into another library" do
    owner = insert(:user)
    object = stored(owner, %{"type" => "Audio", "library" => "https://audio.example/one"})
    refute validate(owner, object, %{"library" => "https://audio.example/two"}).valid?
  end

  test "native family identity cannot be inserted into an ordinary Note" do
    owner = insert(:user)
    refute validate(owner, stored(owner), %{@family => "books"}).valid?
  end

  test "native kind identity cannot be replaced through a generic edit" do
    owner = insert(:user)
    object = stored(owner, %{@family => "books", @kind => "book_work"})
    refute validate(owner, object, %{@kind => "book_edition"}).valid?
  end

  test "unchanged native identity permits an ordinary content edit" do
    owner = insert(:user)

    object =
      stored(owner, %{@family => "longform", @kind => "longform_article", "type" => "Article"})

    assert validate(owner, object, %{"content" => "edited"}).valid?
  end

  test "even an admin cannot use another account's C2S outbox" do
    admin = insert(:user, is_admin: true)
    group = insert(:user, actor_type: "Group")
    conn = Fixture.conn(admin, StatusView)
    result = ActivityPubController.update_outbox(conn, %{"nickname" => group.nickname})
    assert result.status == 403
  end

  test "a body actor cannot grant access to a shared group's stored object" do
    editor = insert(:user, is_moderator: true)
    group = insert(:user, actor_type: "Group")
    post = Fixture.note(group, :public)

    data = %{
      "nickname" => editor.nickname,
      "type" => "Update",
      "actor" => group.ap_id,
      "to" => [@public],
      "cc" => [],
      "object" => Map.put(post.object.data, "content", "attempted impersonation")
    }

    conn = ActivityPubController.update_outbox(Fixture.conn(editor, StatusView), data)
    assert conn.status == 400

    assert Object.normalize(post.object.data["id"], fetch: false).data["content"] ==
             post.object.data["content"]
  end

  test "owning a reply does not authorize an Update targeting the foreign root" do
    owner = insert(:user)
    root = stored(insert(:user))
    _reply = stored(owner, %{"inReplyTo" => root.data["id"]})
    refute validate(owner, root, %{"actor" => owner.ap_id}).valid?
  end

  test "legacy read access remains separate and unchanged" do
    owner = insert(:user)
    reader = insert(:user)
    object = stored(owner, %{"actor" => nil, "attributedTo" => nil})
    # The legacy read clause applies to an absent actor key, not actor: null.
    object =
      Repo.update!(
        Ecto.Changeset.change(object, data: Map.drop(object.data, ["actor", "attributedTo"]))
      )

    assert Object.authorize_access(object, reader) == :ok
    refute validate(reader, object).valid?
  end

  test "a remote identity does not become a local C2S editor" do
    remote = insert(:user, local: false)
    refute validate(remote, stored(remote)).valid?
  end

  test "a confirmed old actor alias retains the same persisted owner" do
    owner = insert(:user)
    old_uri = "https://aliases.example/actor/" <> Ecto.UUID.generate()
    object = stored(owner, %{"actor" => old_uri})

    with_mock User, [:passthrough],
      get_cached_by_ap_id: fn uri ->
        if uri in [owner.ap_id, old_uri], do: owner, else: nil
      end do
      assert validate(owner, object).valid?
    end
  end

  test "malformed stored author data cannot confer ownership" do
    owner = insert(:user)
    refute validate(owner, stored(owner, %{"actor" => 42})).valid?
  end
end

# end of local_update_authority_contract_test.exs
