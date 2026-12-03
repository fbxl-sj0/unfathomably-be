# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Upload.Filter.MogrifunTest do
  use Pleroma.DataCase
  import Mock

  alias Pleroma.Helpers.MediaTransform
  alias Pleroma.Upload
  alias Pleroma.Upload.Filter

  test "apply mogrify filter" do
    tempfile = Path.join(System.tmp_dir!(), "uf-mogrifun-#{Ecto.UUID.generate()}.jpg")

    File.cp!(
      "test/fixtures/image.jpg",
      tempfile
    )

    on_exit(fn -> File.rm(tempfile) end)

    upload = %Upload{
      name: "an… image.jpg",
      content_type: "image/jpeg",
      path: tempfile,
      tempfile: tempfile
    }

    with_mock MediaTransform,
      mogrify: fn path, operations ->
        assert path == upload.tempfile
        assert is_list(operations) and operations != []
        :ok
      end do
      assert Filter.Mogrifun.filter(upload) == {:ok, :filtered}
      assert_called(MediaTransform.mogrify(upload.tempfile, :_))
    end
  end
end

# end of mogrifun_test.exs
