# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Upload.Filter.MogrifyTest do
  use Pleroma.DataCase
  import Mock

  alias Pleroma.Helpers.MediaTransform
  alias Pleroma.Upload.Filter

  test "apply mogrify filter" do
    clear_config([Filter.Mogrify, :args], [{"tint", "40"}])
    tempfile = Path.join(System.tmp_dir!(), "uf-mogrify-#{Ecto.UUID.generate()}.jpg")

    File.cp!(
      "test/fixtures/image.jpg",
      tempfile
    )

    on_exit(fn -> File.rm(tempfile) end)

    upload = %Pleroma.Upload{
      name: "an… image.jpg",
      content_type: "image/jpeg",
      path: tempfile,
      tempfile: tempfile
    }

    with_mock MediaTransform,
      mogrify: fn path, operations ->
        assert path == upload.tempfile
        assert operations == [{"tint", "40"}]
        :ok
      end do
      assert Filter.Mogrify.filter(upload) == {:ok, :filtered}
      assert_called(MediaTransform.mogrify(upload.tempfile, [{"tint", "40"}]))
    end
  end
end

# end of mogrify_test.exs
