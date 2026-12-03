# Unfathomably book catalogue authoring
# ------------------------------------
# File: book_catalogue.ex
# Purpose: Keep bibliographic Author, Work and Edition records distinct from reviews.
# Responsibilities: Typed cached references, resource metadata and edit identity.
# This file does not fetch references, own shelf state, or merge remote catalogues.

defmodule Pleroma.Web.ActivityPub.BookCatalogue do
  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.CustomObject
  alias Pleroma.Web.ActivityPub.Visibility

  @family "https://unfathomably.social/ns#family"
  @kind "https://unfathomably.social/ns#kind"
  @actions %{"book_author" => "author", "book_work" => "work", "book_edition" => "edition"}
  @types %{"author" => "Author", "work" => "Work", "edition" => "Edition"}
  @shared_fields ~w[author_uri author_uris book_action language librarything_key published_at series series_number subtitle viaf]
  @work_fields @shared_fields ++ ~w[bnf_id]
  @edition_fields @shared_fields ++ ~w[format isbn pages publisher]
  @public_fields ~w[id type name title subtitle description bio authors work editions cover image
    languages firstPublishedDate publishedDate isbn10 isbn13 pages physicalFormat publishers
    bnfId librarythingKey viaf
    series seriesNumber lastEditedBy published updated url]

  defp validate_viaf(nil), do: :ok
  defp validate_viaf(""), do: :ok

  defp validate_viaf(value) when is_binary(value) and byte_size(value) <= 20 do
    if Regex.match?(~r/\A[0-9]{1,20}\z/, value),
      do: :ok,
      else: {:error, "VIAF identifiers must contain only digits"}
  end

  defp validate_viaf(_), do: {:error, "VIAF identifiers must contain only digits"}

  defp viaf_identifier(value) when is_binary(value) do
    if validate_viaf(value) == :ok and value != "", do: value, else: nil
  end

  defp viaf_identifier(_), do: nil

  defp put_viaf(object, value) do
    case viaf_identifier(value) do
      nil -> Map.delete(object, "viaf")
      identifier -> Map.put(object, "viaf", identifier)
    end
  end

  def validate_template(template, fields) do
    action = Map.get(@actions, template.kind)

    cond do
      action && fields["book_action"] == action ->
        :ok

      action ->
        {:error, "The catalogue record type cannot be changed"}

      fields["book_action"] in Map.values(@actions) ->
        {:error, "Choose a catalogue template to create a bibliography record"}

      true ->
        :ok
    end
  end

  def validate_creator(%User{local: true, is_active: true}, _family, _fields), do: :ok

  def validate_creator(_user, "books", %{"book_action" => action})
      when action in ["author", "work", "edition"],
      do: {:error, "An active local account is required to edit the catalogue"}

  def validate_creator(_user, _family, _fields), do: :ok

  def validate("books", %{"book_action" => action} = fields, reference, media_ids)
      when action in ["author", "work", "edition"] do
    allowed =
      case action do
        "author" -> ["book_action", "viaf"]
        "work" -> @work_fields
        "edition" -> @edition_fields
      end

    with true <-
           Enum.all?(Map.keys(fields), &(&1 in allowed)) or
             {:error, "These fields do not belong to this catalogue record type"},
         :ok <- validate_catalogue_identifiers(action, fields),
         :ok <- validate_viaf(fields["viaf"]),
         :ok <- validate_parent(action, reference),
         :ok <- validate_author_references(fields),
         true <- length(media_ids) <= 1 or {:error, "Choose at most one book cover"},
         true <-
           action != "author" or media_ids == [] or
             {:error, "Author records do not take a book cover"} do
      :ok
    end
  end

  def validate("books", %{"author_uris" => _}, _reference, _media_ids),
    do: {:error, "Author lists belong to work or edition catalogue records"}

  def validate("books", fields, _reference, _media_ids) when is_map(fields) do
    if Enum.any?(["bnf_id", "librarything_key"], &Map.has_key?(fields, &1)) do
      {:error, "Catalogue identifiers belong to work or edition records"}
    else
      :ok
    end
  end

  def validate(_family, _fields, _reference, _media_ids), do: :ok

  def validate_visibility("books", %{"book_action" => action}, visibility)
      when action in ["author", "work", "edition"] do
    if visibility == "public",
      do: :ok,
      else: {:error, "Catalogue metadata is public; keep private reading state on your shelf"}
  end

  def validate_visibility(_family, _fields, _visibility), do: :ok

  # ActivityDraft filters unowned uploads. A catalogue editor must not report
  # success after silently losing the cover that the user selected.
  def validate_uploaded_media("books", %{"book_action" => action}, media_ids, object)
      when action in ["author", "work", "edition"] do
    attachments = object["attachment"] || []

    if is_list(attachments) && length(media_ids) == length(attachments),
      do: :ok,
      else: {:error, "The selected cover was not found or does not belong to your account"}
  end

  def validate_uploaded_media(_family, _fields, _media_ids, _object), do: :ok

  def validate_cover("books", %{"book_action" => action}, object)
      when action in ["work", "edition"] do
    case object["attachment"] do
      nil ->
        :ok

      [] ->
        :ok

      [%{} = attachment] ->
        mime = attachment["mediaType"]

        if is_binary(mime) && String.starts_with?(String.downcase(mime), "image/") &&
             is_binary(attachment_url(attachment["url"])),
           do: :ok,
           else: {:error, "The book cover must be an uploaded image"}

      _ ->
        {:error, "Choose at most one uploaded book cover"}
    end
  end

  def validate_cover(_family, _fields, _object), do: :ok

  # Catalogue edits reuse normal actor authorization, but cannot turn a review
  # into a work or overwrite a remote resource with a locally named template.
  def update_identity?(%Activity{local: local}, object, template) do
    case Map.fetch(@actions, template.kind) do
      {:ok, action} ->
        local == true && object[@family] == "books" && object[@kind] == template.kind &&
          CustomObject.short_type(object["type"]) == @types[action]

      :error ->
        true
    end
  end

  def validate_author_update(object, fields) do
    if catalogue_object?(object) and length(List.wrap(object["authors"])) > 1 and
         not Map.has_key?(fields, "author_uris") do
      {:error,
       "This record has multiple authors; reload an editor that submits the complete list"}
    else
      :ok
    end
  end

  def put_fields(object, title, _reference, %{"book_action" => "author"} = fields) do
    object
    |> Map.put("name", title)
    |> Map.put("bio", object["content"] || "")
    |> Map.put("lastEditedBy", object["actor"])
    |> put_viaf(fields["viaf"])
  end

  def put_fields(object, title, reference, %{"book_action" => action} = fields)
      when action in ["work", "edition"] do
    metadata = %{
      "title" => title,
      "subtitle" => fields["subtitle"],
      "description" => object["content"] || "",
      "authors" =>
        Map.get(
          fields,
          "author_uris",
          if(fields["author_uri"], do: [fields["author_uri"]], else: [])
        ),
      "languages" => if(fields["language"], do: [fields["language"]], else: []),
      "series" => fields["series"],
      "seriesNumber" => fields["series_number"],
      "librarythingKey" => clean_catalogue_identifier(fields["librarything_key"]),
      "viaf" => viaf_identifier(fields["viaf"]),
      "lastEditedBy" => object["actor"]
    }

    metadata =
      if action == "edition" do
        Map.merge(metadata, %{
          "work" => reference,
          "pages" => fields["pages"],
          "physicalFormat" => fields["format"],
          "publishers" => if(fields["publisher"], do: [fields["publisher"]], else: []),
          "publishedDate" => fields["published_at"]
        })
        |> put_isbn(fields["isbn"])
      else
        Map.merge(metadata, %{
          "editions" => [],
          "firstPublishedDate" => fields["published_at"],
          "bnfId" => clean_catalogue_identifier(fields["bnf_id"])
        })
      end

    object
    |> Map.merge(Map.reject(metadata, fn {_key, value} -> is_nil(value) end))
    |> put_cover()
  end

  def catalogue_object?(%{} = object) do
    action = Map.get(@actions, object[@kind])

    object[@family] == "books" && is_binary(action) &&
      CustomObject.short_type(object["type"]) == Map.get(@types, action)
  end

  def catalogue_object?(_object), do: false

  def response(%Activity{} = activity, %Object{data: data}) do
    %{
      catalogue_record: %{
        activity_id: activity.id,
        id: data["id"],
        object: Map.take(data, @public_fields)
      }
    }
  end

  defp validate_parent("edition", reference) do
    if cached_public_type?(reference, "Work"),
      do: :ok,
      else: {:error, "Choose a known public work for this edition"}
  end

  defp validate_parent(_action, nil), do: :ok

  defp validate_parent(_action, _reference),
    do: {:error, "Only an edition has a parent work"}

  defp validate_author_references(%{"author_uris" => references} = fields) do
    cond do
      Map.has_key?(fields, "author_uri") ->
        {:error, "Choose an author list or a single author, not both"}

      not is_list(references) or length(references) > 8 ->
        {:error, "Choose at most eight catalogue authors"}

      length(Enum.uniq(references)) != length(references) ->
        {:error, "Choose each catalogue author only once"}

      true ->
        Enum.reduce_while(references, :ok, fn reference, :ok ->
          result =
            if is_binary(reference),
              do: validate_author_reference(reference),
              else: {:error, "Choose a known public catalogue author"}

          case result do
            :ok -> {:cont, :ok}
            error -> {:halt, error}
          end
        end)
    end
  end

  defp validate_author_references(fields), do: validate_author_reference(fields["author_uri"])

  defp validate_author_reference(nil), do: :ok

  defp validate_author_reference(reference) do
    if cached_public_type?(reference, "Author"),
      do: :ok,
      else: {:error, "Choose a known public catalogue author"}
  end

  # References are already bounded HTTP(S) values at the NativeObject boundary.
  # This check is cache-only and accepts ordinary unaudienced catalogue data,
  # while refusing a cached resource carrying an explicitly private audience.
  defp cached_public_type?(reference, expected) when is_binary(reference) do
    case Object.get_cached_by_ap_id(reference) do
      %Object{data: data} ->
        types = List.wrap(data["type"])

        expected in Enum.map(types, &CustomObject.short_type/1) &&
          (Visibility.is_public?(data) ||
             Enum.all?(~w[to cc bto bcc audience], &is_nil(data[&1])))

      _ ->
        false
    end
  end

  defp cached_public_type?(_reference, _expected), do: false

  defp put_isbn(metadata, nil), do: metadata

  defp put_isbn(metadata, isbn) do
    compact = isbn |> String.replace(~r/[\s-]/u, "") |> String.upcase()
    key = if byte_size(compact) == 10, do: "isbn10", else: "isbn13"
    Map.put(metadata, key, compact)
  end

  defp validate_catalogue_identifiers("work", fields) do
    with :ok <- validate_catalogue_identifier(fields["bnf_id"]) do
      validate_catalogue_identifier(fields["librarything_key"])
    end
  end

  defp validate_catalogue_identifiers("edition", fields),
    do: validate_catalogue_identifier(fields["librarything_key"])

  defp validate_catalogue_identifiers(_action, _fields), do: :ok

  defp validate_catalogue_identifier(value) when value in [nil, ""], do: :ok

  defp validate_catalogue_identifier(value) when is_binary(value) do
    if String.valid?(value) and byte_size(value) <= 255 and
         not Regex.match?(~r/\p{C}/u, value) do
      :ok
    else
      {:error, "Catalogue identifiers must be plain text up to 255 bytes"}
    end
  end

  defp validate_catalogue_identifier(_value),
    do: {:error, "Catalogue identifiers must be plain text up to 255 bytes"}

  defp clean_catalogue_identifier(value) when is_binary(value) do
    case String.trim(value) do
      "" -> nil
      identifier -> identifier
    end
  end

  defp clean_catalogue_identifier(_value), do: nil

  defp put_cover(%{"attachment" => %{} = attachment} = object),
    do: put_cover(Map.put(object, "attachment", [attachment]))

  defp put_cover(%{"attachment" => [attachment]} = object) do
    cover = %{
      "type" => "Image",
      "url" => attachment_url(attachment["url"]),
      "name" => attachment["name"] || "",
      "mediaType" => attachment["mediaType"]
    }

    object |> Map.put("cover", cover) |> Map.put("image", cover)
  end

  defp put_cover(object), do: object
  defp attachment_url(url) when is_binary(url), do: url
  defp attachment_url(%{"href" => url}) when is_binary(url), do: url
  defp attachment_url(%{"url" => url}), do: attachment_url(url)
  defp attachment_url(urls) when is_list(urls), do: Enum.find_value(urls, &attachment_url/1)
  defp attachment_url(_url), do: nil
end

# end of book_catalogue.ex
