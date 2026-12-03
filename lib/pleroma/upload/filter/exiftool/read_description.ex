# Pleroma: A lightweight social networking server
# Copyright © 2017-2021 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: read_description.ex
# Read optional descriptions with bounded, read-only local tool access.
# Does not modify media, weaken upload validation or grant decoder network access.

defmodule Pleroma.Upload.Filter.Exiftool.ReadDescription do
  @moduledoc """
  Gets a valid description from the related EXIF tags and provides them in the response if no description is provided yet.
  It will first check ImageDescription, when that doesn't probide a valid description, it will check iptc:Caption-Abstract.
  A valid description means the fields are filled in and not too long (see `:instance, :description_limit`).
  """
  @behaviour Pleroma.Upload.Filter

  alias Pleroma.Helpers.MediaCommand

  def filter(%Pleroma.Upload{description: description})
      when is_binary(description),
      do: {:ok, :noop}

  def filter(%Pleroma.Upload{tempfile: file} = upload),
    do: {:ok, :filtered, upload |> Map.put(:description, read_description_from_exif_data(file))}

  def filter(_), do: {:ok, :noop}

  defp read_description_from_exif_data(file) do
    nil
    |> read_when_empty(file, "-ImageDescription")
    |> read_when_empty(file, "-iptc:Caption-Abstract")
  end

  defp read_when_empty(current_description, _, _) when is_binary(current_description),
    do: current_description

  defp read_when_empty(_, file, tag) do
    if File.exists?(file) do
      read_existing_file(file, tag)
    end
  end

  defp read_existing_file(file, tag) do
    with {:ok, tag_content} <-
           MediaCommand.run_readonly(
             "exiftool",
             ["-config", "", "-q", "-q", "-b", "-s3", tag, "--", Path.expand(file)],
             read_paths: [file]
           ),
         true <- String.valid?(tag_content) do
      tag_content = String.trim(tag_content)
      limit = Pleroma.Config.get([:instance, :description_limit], 5_000)

      if tag_content != "" and is_integer(limit) and limit >= 0 and
           String.length(tag_content) <= limit,
         do: tag_content,
         else: nil
    else
      _ -> nil
    end
  end
end

# end of read_description.ex
