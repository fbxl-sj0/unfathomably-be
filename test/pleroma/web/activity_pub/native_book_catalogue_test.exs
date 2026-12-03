# Unfathomably book catalogue regression suite
# File: native_book_catalogue_test.exs
# Purpose: Qualify bibliography creation, ownership and quiet social behavior.
# Responsibilities: Resource kinds, typed references, metadata and API responses.
# This suite does not write production records or prove external peer delivery.

defmodule Pleroma.Web.ActivityPub.NativeBookCatalogueTest do
  use Pleroma.DataCase, async: true
  import Pleroma.Factory

  alias Pleroma.Notification
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.BookCatalogue
  alias Pleroma.Web.ActivityPub.CustomObject
  alias Pleroma.Web.ActivityPub.NativeObject
  alias Pleroma.Web.CommonAPI

  defp params(template, overrides \\ %{}) do
    Map.merge(
      %{
        template: template,
        title: "A useful book title",
        content: "Bibliographic description",
        fields: %{}
      },
      overrides
    )
  end

  defp created!(user, template, overrides \\ %{}) do
    assert {:ok, activity} = NativeObject.create(user, params(template, overrides))
    assert %Object{} = object = Object.normalize(activity, fetch: false)
    {activity, object}
  end

  defp cached(type, audience \\ nil) do
    data = %{
      "id" => "https://catalogue.example/objects/" <> Ecto.UUID.generate(),
      "type" => type,
      "title" => "Known work",
      "name" => "Known author"
    }

    data = if audience, do: Map.put(data, "to", audience), else: data
    Repo.insert!(%Object{data: data})
  end

  test "a work is a bibliography resource rather than a review" do
    user = insert(:user)
    {_activity, object} = created!(user, "book_work")
    assert object.data["type"] == "Work"
    assert object.data["title"] == "A useful book title"
    assert is_binary(object.data["description"])
    assert object.data["authors"] == []
    assert CustomObject.class(object.data) == "resource"
    refute CustomObject.timeline_object?(object.data)
    refute Map.has_key?(object.data, "inReplyToBook")
  end

  test "author records preserve a distinct type and a biography" do
    user = insert(:user)
    {_activity, object} = created!(user, "book_author", %{title: "Catalogue Author"})
    assert object.data["type"] == "Author"
    assert object.data["name"] == "Catalogue Author"
    assert object.data["lastEditedBy"] == user.ap_id
    assert is_binary(object.data["bio"])
    refute CustomObject.timeline_object?(object.data)
  end

  test "an edition refers to a known work and carries edition-only metadata" do
    user = insert(:user)
    {_work_activity, work} = created!(user, "book_work")

    {_activity, object} =
      created!(user, "book_edition", %{
        reference_url: work.data["id"],
        fields: %{
          isbn: "978-0-14-032872-1",
          pages: 240,
          format: "Paperback",
          publisher: "Test Publisher",
          published_at: "2026-10-04"
        }
      })

    assert object.data["type"] == "Edition"
    assert object.data["work"] == work.data["id"]
    assert object.data["isbn13"] == "9780140328721"
    assert object.data["pages"] == 240
    assert object.data["physicalFormat"] == "Paperback"
    assert object.data["publishers"] == ["Test Publisher"]
    assert object.data["publishedDate"] == "2026-10-04"
    refute CustomObject.timeline_object?(object.data)
  end

  test "work and edition records preserve BookWyrm catalogue identifiers" do
    user = insert(:user)

    {_work_activity, work} =
      created!(user, "book_work", %{
        fields: %{bnf_id: "ark:/12148/cb119905246", librarything_key: "work-123"}
      })

    assert work.data["bnfId"] == "ark:/12148/cb119905246"
    assert work.data["librarythingKey"] == "work-123"

    {_edition_activity, edition} =
      created!(user, "book_edition", %{
        reference_url: work.data["id"],
        fields: %{librarything_key: "edition-456"}
      })

    assert edition.data["librarythingKey"] == "edition-456"
    refute Map.has_key?(edition.data, "bnfId")
  end

  test "catalogue identifiers are bounded and unavailable to ordinary book posts" do
    oversized = String.duplicate("x", 256)

    assert {:error, "Catalogue identifiers must be plain text up to 255 bytes"} =
             BookCatalogue.validate(
               "books",
               %{"book_action" => "work", "bnf_id" => oversized},
               nil,
               []
             )

    assert {:error, "Catalogue identifiers must be plain text up to 255 bytes"} =
             BookCatalogue.validate(
               "books",
               %{
                 "book_action" => "work",
                 "bnf_id" => oversized,
                 "librarything_key" => "valid-work-key"
               },
               nil,
               []
             )

    assert {:error, "Catalogue identifiers belong to work or edition records"} =
             BookCatalogue.validate(
               "books",
               %{"book_action" => "review", "librarything_key" => "work-123"},
               nil,
               []
             )
  end

  test "a cached public catalogue author is linked as an author resource" do
    user = insert(:user)
    author = cached("Author")

    {_activity, work} =
      created!(user, "book_work", %{
        fields: %{author_uri: author.data["id"], subtitle: "A subtitle", language: "en"}
      })

    assert work.data["authors"] == [author.data["id"]]
    assert work.data["subtitle"] == "A subtitle"
    assert work.data["languages"] == ["en"]
  end

  test "BookWyrm VIAF identifiers are retained and reject URL-shaped values" do
    author =
      BookCatalogue.put_fields(
        %{"actor" => "https://local.example/users/reader", "content" => "Biography"},
        "Author",
        nil,
        %{"book_action" => "author", "viaf" => "123456"}
      )

    work =
      BookCatalogue.put_fields(
        %{"actor" => "https://local.example/users/reader", "content" => "Description"},
        "Work",
        nil,
        %{"book_action" => "work", "viaf" => "654321"}
      )

    assert author["viaf"] == "123456"
    assert work["viaf"] == "654321"

    assert :ok =
             BookCatalogue.validate(
               "books",
               %{"book_action" => "author", "viaf" => "123456"},
               nil,
               []
             )

    assert {:error, "VIAF identifiers must contain only digits"} =
             BookCatalogue.validate(
               "books",
               %{"book_action" => "author", "viaf" => "https://viaf.org/viaf/123456/"},
               nil,
               []
             )
  end

  test "an edition may reference a public remote work without editing it" do
    user = insert(:user)
    work = cached("Work")
    original = work.data
    {_activity, edition} = created!(user, "book_edition", %{reference_url: work.data["id"]})
    assert edition.data["work"] == work.data["id"]
    assert Repo.get!(Object, work.id).data == original
  end

  test "an ISBN-10 is serialized as an edition identifier rather than an ISBN-13" do
    user = insert(:user)
    work = cached("Work")

    {_activity, edition} =
      created!(user, "book_edition", %{
        reference_url: work.data["id"],
        fields: %{isbn: "0-14-032872-6"}
      })

    assert edition.data["isbn10"] == "0140328726"
    refute Map.has_key?(edition.data, "isbn13")
  end

  test "an edition cannot link an ordinary web page or unknown work" do
    user = insert(:user)

    assert {:error, "Choose a known public work for this edition"} =
             NativeObject.create(
               user,
               params("book_edition", %{reference_url: "https://catalogue.example/missing"})
             )

    assert {:error, "Choose a known public work for this edition"} =
             NativeObject.create(user, params("book_edition"))
  end

  test "an author cannot be substituted for the parent work" do
    user = insert(:user)
    author = cached("Author")

    assert {:error, "Choose a known public work for this edition"} =
             NativeObject.create(
               user,
               params("book_edition", %{reference_url: author.data["id"]})
             )
  end

  test "a private cached work is not exposed through a new public edition" do
    user = insert(:user)
    work = cached("Work", [user.ap_id])

    assert {:error, "Choose a known public work for this edition"} =
             NativeObject.create(user, params("book_edition", %{reference_url: work.data["id"]}))
  end

  test "a user profile is not a catalogue author record" do
    user = insert(:user)
    actor = cached("Person")

    assert {:error, "Choose a known public catalogue author"} =
             NativeObject.create(
               user,
               params("book_work", %{fields: %{author_uri: actor.data["id"]}})
             )
  end

  test "work records reject edition-only fields instead of inventing an edition" do
    user = insert(:user)

    assert {:error, "These fields do not belong to this catalogue record type"} =
             NativeObject.create(user, params("book_work", %{fields: %{pages: 240}}))
  end

  test "catalogue template identity cannot be overridden by a request field" do
    user = insert(:user)

    assert {:error, "The catalogue record type cannot be changed"} =
             NativeObject.create(user, params("book_work", %{fields: %{book_action: "edition"}}))

    assert {:error, "Choose a catalogue template to create a bibliography record"} =
             NativeObject.create(user, params("books", %{fields: %{book_action: "work"}}))
  end

  test "private reading state is not confused with private catalogue metadata" do
    user = insert(:user)

    assert {:error, "Catalogue metadata is public; keep private reading state on your shelf"} =
             NativeObject.create(user, params("book_work", %{visibility: "private"}))
  end

  test "a remote or inactive actor cannot author a local catalogue" do
    remote = insert(:user, local: false)
    inactive = insert(:user, is_active: false)

    for user <- [remote, inactive] do
      assert {:error, "An active local account is required to edit the catalogue"} =
               NativeObject.create(user, params("book_work"))
    end
  end

  test "metadata responses retain canonical resource identity without private internal fields" do
    user = insert(:user)
    {activity, object} = created!(user, "book_work")

    assert %{catalogue_record: %{activity_id: id, id: object_id, object: public}} =
             BookCatalogue.response(activity, object)

    assert id == activity.id
    assert object_id == object.data["id"]
    assert public["type"] == "Work"
    refute Map.has_key?(public, "_unfathomably_native")
    refute Map.has_key?(public, "bto")
    refute Map.has_key?(public, "bcc")
  end

  test "bibliography records stay off the public social timeline and do not create notifications" do
    user = insert(:user)
    {activity, _object} = created!(user, "book_work")
    assert {:ok, post} = CommonAPI.post(user, %{status: "A normal public social post"})
    ids = ActivityPub.fetch_public_activities(%{}) |> Enum.map(& &1.id)
    assert post.id in ids
    refute activity.id in ids

    refute Repo.exists?(
             from(notification in Notification, where: notification.activity_id == ^activity.id)
           )
  end

  test "an owner may edit a work without changing its canonical identity" do
    user = insert(:user)
    {activity, original} = created!(user, "book_work")

    assert {:ok, updated} =
             NativeObject.update(
               user,
               activity.id,
               params("book_work", %{title: "Corrected title", content: "Corrected description"})
             )

    object = Object.normalize(updated, fetch: false)
    assert object.data["id"] == original.data["id"]
    assert object.data["published"] == original.data["published"]
    assert object.data["type"] == "Work"
    assert object.data["title"] == "Corrected title"
  end

  test "an owner cannot turn a work into an edition while editing" do
    user = insert(:user)
    {activity, original} = created!(user, "book_work")

    assert {:error, _reason} =
             NativeObject.update(
               user,
               activity.id,
               params("book_edition", %{reference_url: original.data["id"]})
             )

    assert Repo.get!(Object, original.id).data["type"] == "Work"
  end

  test "another local user cannot edit a catalogue owner resource" do
    owner = insert(:user)
    other = insert(:user)
    {activity, original} = created!(owner, "book_work")

    assert {:error, :forbidden} =
             NativeObject.update(other, activity.id, params("book_work", %{title: "Not mine"}))

    assert Repo.get!(Object, original.id).data["title"] == original.data["title"]
  end

  test "book cover projection accepts a singleton attachment object" do
    attachment = %{
      "mediaType" => "image/png",
      "name" => "Cover",
      "url" => [%{"href" => "https://example.test/cover.png"}]
    }

    work =
      Pleroma.Web.ActivityPub.BookCatalogue.put_fields(
        %{"attachment" => attachment},
        "Example book",
        nil,
        %{"book_action" => "work"}
      )

    assert work["cover"]["url"] == "https://example.test/cover.png"
  end

  test "cover validation rejects non-image uploads and preserves uploaded image URLs" do
    fields = %{"book_action" => "edition"}

    assert {:error, "The book cover must be an uploaded image"} =
             BookCatalogue.validate_cover("books", fields, %{
               "attachment" => [
                 %{"mediaType" => "video/mp4", "url" => "https://example.test/video.mp4"}
               ]
             })

    image = %{
      "mediaType" => "image/png",
      "name" => "Cover",
      "url" => [%{"href" => "https://example.test/cover.png"}]
    }

    assert :ok = BookCatalogue.validate_cover("books", fields, %{"attachment" => [image]})

    work =
      BookCatalogue.put_fields(
        %{
          "actor" => "https://example.test/users/reader",
          "content" => "Description",
          "attachment" => [image]
        },
        "A title",
        nil,
        %{"book_action" => "work"}
      )

    assert work["cover"] == %{
             "type" => "Image",
             "name" => "Cover",
             "url" => "https://example.test/cover.png",
             "mediaType" => "image/png"
           }
  end
end

# end of native_book_catalogue_test.exs
