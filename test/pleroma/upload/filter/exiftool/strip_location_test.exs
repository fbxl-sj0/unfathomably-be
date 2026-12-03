# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Upload.Filter.Exiftool.StripLocationTest do
  use Pleroma.DataCase, async: true
  alias Pleroma.Upload.Filter

  test "apply exiftool filter" do
    assert Pleroma.Utils.command_available?("exiftool")
    tempfile = Path.join(System.tmp_dir!(), "uf-gps-#{Ecto.UUID.generate()}.jpg")

    File.cp!(
      "test/fixtures/DSCN0010.jpg",
      tempfile
    )

    on_exit(fn -> File.rm(tempfile) end)

    upload = %Pleroma.Upload{
      name: "image_with_GPS_data.jpg",
      content_type: "image/jpeg",
      path: Path.absname("test/fixtures/DSCN0010.jpg"),
      tempfile: tempfile
    }

    assert Filter.Exiftool.StripLocation.filter(upload) == {:ok, :filtered}

    {exif_original, 0} = System.cmd("exiftool", ["test/fixtures/DSCN0010.jpg"])
    {exif_filtered, 0} = System.cmd("exiftool", [tempfile])

    refute exif_original == exif_filtered
    assert String.match?(exif_original, ~r/GPS/)
    refute String.match?(exif_filtered, ~r/GPS/)
  end

  for {fixture, content_type} <- [
        {"strip_location_gps.webp", "image/webp"},
        {"strip_location_gps.heic", "image/heic"}
      ] do
    test "strips GPS metadata from #{fixture}" do
      assert Pleroma.Utils.command_available?("exiftool")

      source = Path.join("test/fixtures", unquote(fixture))

      tempfile =
        Path.join(System.tmp_dir!(), "uf-gps-#{Ecto.UUID.generate()}#{Path.extname(source)}")

      File.cp!(source, tempfile)
      on_exit(fn -> File.rm(tempfile) end)

      upload = %Pleroma.Upload{
        name: Path.basename(source),
        content_type: unquote(content_type),
        path: Path.absname(source),
        tempfile: tempfile
      }

      assert String.trim(gps_tags(tempfile)) != ""
      assert Filter.Exiftool.StripLocation.filter(upload) == {:ok, :filtered}
      assert gps_tags(tempfile) == ""
    end
  end

  test "keeps SVG uploads unchanged" do
    upload = %Pleroma.Upload{name: "sample.svg", content_type: "image/svg+xml"}
    assert Filter.Exiftool.StripLocation.filter(upload) == {:ok, :noop}
  end

  test "fails closed when a supported image cannot be read" do
    upload = %Pleroma.Upload{
      name: "missing.webp",
      content_type: "image/webp",
      tempfile: Path.join(System.tmp_dir!(), "missing-#{Ecto.UUID.generate()}.webp")
    }

    assert {:error, _reason} = Filter.Exiftool.StripLocation.filter(upload)
  end

  test "fails closed when a supported image has no tempfile" do
    upload = %Pleroma.Upload{name: "missing.webp", content_type: "image/webp"}
    assert {:error, :invalid_tempfile} = Filter.Exiftool.StripLocation.filter(upload)
  end

  defp gps_tags(path) do
    {output, 0} = System.cmd("exiftool", ["-m", "-q", "-q", "-s", "-GPS:all", path])
    output
  end
end

# end of strip_location_test.exs
