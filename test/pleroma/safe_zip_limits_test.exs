# Unfathomably BE: ZIP preflight resource budgets.
# File: safe_zip_limits_test.exs
# Exercises small synthetic archives, not network downloads or real user media.

defmodule Pleroma.SafeZipLimitsTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.SafeZip

  @tag :tmp_dir
  test "rejects excessive expanded size before writing files", %{tmp_dir: dir} do
    clear_config([SafeZip, :max_file_bytes], 8)
    archive = archive([{~c"large.txt", "123456789"}])

    assert {:error, "Expanded ZIP exceeds size limit"} = SafeZip.unzip_data(archive, dir)
    refute File.exists?(Path.join(dir, "large.txt"))
  end

  @tag :tmp_dir
  test "counts the total expanded size across entries", %{tmp_dir: dir} do
    clear_config([SafeZip, :max_total_bytes], 8)
    archive = archive([{~c"one.txt", "12345"}, {~c"two.txt", "67890"}])

    assert {:error, "Expanded ZIP exceeds size limit"} = SafeZip.unzip_data(archive, dir)
    refute File.exists?(Path.join(dir, "one.txt"))
  end

  @tag :tmp_dir
  test "bounds entry count including archives of small files", %{tmp_dir: dir} do
    clear_config([SafeZip, :max_entries], 1)
    archive = archive([{~c"one.txt", "1"}, {~c"two.txt", "2"}])

    assert {:error, "Too many entries in ZIP"} = SafeZip.unzip_data(archive, dir)
  end

  @tag :tmp_dir
  test "accepts an archive exactly at its configured budgets", %{tmp_dir: dir} do
    clear_config([SafeZip, :max_entries], 1)
    clear_config([SafeZip, :max_file_bytes], 4)
    clear_config([SafeZip, :max_total_bytes], 4)

    assert {:ok, _} = SafeZip.unzip_data(archive([{~c"small.txt", "1234"}]), dir)
    assert File.read!(Path.join(dir, "small.txt")) == "1234"
  end

  defp archive(files) do
    {:ok, {_name, data}} = :zip.create(~c"limits.zip", files, [:memory])
    data
  end
end

# end of safe_zip_limits_test.exs
