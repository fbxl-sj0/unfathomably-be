# Project: Unfathomably backend
# File: media_reference.ex
# Purpose: find stored media dependencies without assuming one vocabulary.
# Responsibilities: indexed object/profile lookups and upload-row provenance.
# Does not authorize deletion, fetch remote data, or perform storage operations.

defmodule Pleroma.MediaReference do
  import Ecto.Query

  alias Pleroma.Activity
  alias Pleroma.BookShelfEntry
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.ScheduledActivity
  alias Pleroma.User

  # Protection failures must reach the worker's retry path. A large or broken
  # query is not evidence that an uploaded file is unused.
  @query_timeout :timer.seconds(15)

  # Upload.store emits this bounded metadata shape; ActivityPub.upload adds
  # actor and stores it without publishing a Create. Unknown extra fields are
  # treated conservatively as resource data, not disposable upload metadata.
  @upload_fields ~w[id type mediaType url name width height blurhash size duration bitrate actor]
  @upload_types ~w[Document Image Audio Video]

  def upload_metadata?(%Object{data: data}) when is_map(data) do
    with true <- data["type"] in @upload_types,
         true <- is_binary(data["name"]),
         [_ | _] <- data["url"],
         true <- Enum.all?(Map.keys(data), &(&1 in @upload_fields)),
         true <- local_object_id?(data["id"]) do
      not published_object?(data["id"])
    else
      _ -> false
    end
  end

  def upload_metadata?(_object), do: false

  def referenced?(references, upload_ids) when is_list(references) and is_list(upload_ids) do
    candidates =
      references
      |> Enum.filter(&is_binary/1)
      |> Enum.uniq()
      |> Enum.map(fn reference -> %{"uris" => [reference]} end)

    candidates != [] and
      (object_reference?(candidates, upload_ids) or profile_reference?(candidates) or
         scheduled_reference?(candidates, upload_ids) or
         shelf_reference?(candidates, references) or report_reference?(candidates))
  end

  defp object_reference?(candidates, upload_ids) do
    # The candidates are known upload rows, not arbitrary objects matching a
    # URL. Exclude every matching upload row so duplicated upload metadata does
    # not pin itself forever; live resources remain part of the indexed search.
    from(object in Object,
      where: object.id not in ^upload_ids,
      where: fragment("(?->>'type') IS DISTINCT FROM 'Tombstone'", object.data),
      where:
        fragment(
          "public.unfathomably_media_reference_uris_v1(?) @> ANY(?)",
          object.data,
          type(^candidates, {:array, :map})
        )
    )
    |> Repo.exists?(timeout: @query_timeout)
  end

  defp profile_reference?(candidates) do
    from(user in User,
      where:
        fragment(
          "public.unfathomably_profile_media_reference_uris_v1(?, ?, ?) @> ANY(?)",
          user.avatar,
          user.banner,
          user.background,
          type(^candidates, {:array, :map})
        )
    )
    |> Repo.exists?(timeout: @query_timeout)
  end

  defp local_object_id?(id) when is_binary(id) do
    endpoint = URI.parse(Pleroma.Web.Endpoint.url())
    object = URI.parse(id)

    object.scheme in ["http", "https"] and object.host == endpoint.host and
      object.port == endpoint.port and is_binary(object.path) and
      String.starts_with?(object.path, "/objects/")
  rescue
    URI.Error -> false
  end

  defp local_object_id?(_id), do: false

  defp published_object?(id) do
    from(activity in Activity,
      where: fragment("?->>'type' = 'Create'", activity.data),
      where: fragment("associated_object_id(?) = ?", activity.data, ^id)
    )
    |> Repo.exists?(timeout: @query_timeout)
  end

  # These workflows retain media independently of a published Object. Older
  # scheduled rows can contain only upload IDs, while current rows also retain
  # attachment snapshots. Treat both representations as references.
  defp scheduled_reference?(candidates, upload_ids) do
    ids =
      upload_ids
      |> Enum.filter(&is_integer/1)
      |> Enum.uniq()
      |> Enum.flat_map(fn id ->
        [%{"media_ids" => [id]}, %{"media_ids" => [to_string(id)]}]
      end)

    from(scheduled in ScheduledActivity,
      where:
        fragment(
          "public.unfathomably_media_reference_uris_v1(?) @> ANY(?)",
          scheduled.params,
          type(^candidates, {:array, :map})
        ) or fragment("? @> ANY(?)", scheduled.params, type(^ids, {:array, :map}))
    )
    |> Repo.exists?(timeout: @query_timeout)
  end

  defp shelf_reference?(candidates, references) do
    references = Enum.filter(references, &is_binary/1)

    from(shelf in BookShelfEntry,
      where:
        fragment(
          "public.unfathomably_media_reference_uris_v1(?) @> ANY(?)",
          shelf.presentation,
          type(^candidates, {:array, :map})
        ) or shelf.book_uri in ^references
    )
    |> Repo.exists?(timeout: @query_timeout)
  end

  defp report_reference?(candidates) do
    from(report in Activity,
      # Keep this fixed predicate literal so PostgreSQL can use the partial
      # report index even when the URI candidates use a generic prepared plan.
      where: fragment("?->>'type' = 'Flag'", report.data),
      where:
        fragment(
          "public.unfathomably_media_reference_uris_v1(?) @> ANY(?)",
          report.data,
          type(^candidates, {:array, :map})
        )
    )
    |> Repo.exists?(timeout: @query_timeout)
  end
end

# end of media_reference.ex
