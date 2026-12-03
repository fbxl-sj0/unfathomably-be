# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Upload.Filter.Exiftool.StripLocation do
  @moduledoc """
  Strips GPS tags through a private copy and atomically commits success.
  Also strips or replaces filesystem metadata e.g., timestamps.
  """
  @behaviour Pleroma.Upload.Filter

  alias Pleroma.Helpers.MediaTransform

  # The legacy filter skipped these containers even though uploads may carry GPS data.
  @exif_stripper_content_types [
    "image/avif",
    "image/avif-sequence",
    "image/heic",
    "image/heic-sequence",
    "image/heif",
    "image/heif-sequence",
    "image/webp"
  ]

  def filter(%Pleroma.Upload{tempfile: file, content_type: type})
      when type in @exif_stripper_content_types and is_binary(file) and file != "" do
    case ExifStripper.GpsStripper.strip_gps_data(file, file) do
      :ok -> {:ok, :filtered}
      :noop -> {:ok, :noop}
      {:error, _} = error -> error
    end
  end

  def filter(%Pleroma.Upload{content_type: type}) when type in @exif_stripper_content_types,
    do: {:error, :invalid_tempfile}

  def filter(%Pleroma.Upload{content_type: "image/svg" <> _}), do: {:ok, :noop}

  def filter(%Pleroma.Upload{tempfile: file, content_type: "image" <> _}) do
    # Failure aborts the upload. Privacy stripping must not silently retain GPS
    # data just because the protected result is larger or the codec failed.
    case MediaTransform.run(file, :exiftool, [
           "-config",
           "",
           "-overwrite_original",
           "-gps:all=",
           "-png:all=",
           "--"
         ]) do
      :ok -> {:ok, :filtered}
      {:error, _} = error -> error
    end
  end

  def filter(_), do: {:ok, :noop}
end

# end of strip_location.ex
