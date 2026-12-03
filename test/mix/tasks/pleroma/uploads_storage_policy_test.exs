# Project: Unfathomably media migration
# File: uploads_storage_policy_test.exs
# Purpose: Exercise the real CLI through its selected adapter without cloud IO.
# Responsibilities: Replica retention, lossy-key refusal and failure preservation.
# This file does not claim real NAS/peer replication or live S3 durability.

defmodule Mix.Tasks.Pleroma.UploadsStoragePolicyTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Mox

  alias Pleroma.Upload
  alias Pleroma.Uploaders.Local
  alias Pleroma.Uploaders.S3
  alias Pleroma.UploadStorageFixture, as: Fixture

  @moduletag capture_log: true

  setup :set_mox_global
  setup :verify_on_exit!

  setup do
    context = Fixture.new()
    clear_config([Local, :uploads], context.media)
    clear_config([Upload, :uploader], Local)
    clear_config([Upload, :base_url], nil)

    clear_config([S3],
      bucket: "fixture-bucket",
      public_endpoint: "https://objects.example",
      ex_aws_impl: Pleroma.Uploaders.S3.ExAwsMock
    )

    context
  end

  test "default migration retains complete local replicas and does not export Syncthing metadata",
       context do
    path = put(context, "safe.jpg")
    owner = self()

    expect(Pleroma.Uploaders.S3.ExAwsMock, :request, fn operation ->
      assert operation.body == context.bytes
      send(owner, {:stored_key, operation.path})
      {:ok, :ok}
    end)

    run([])
    assert_receive {:stored_key, "safe.jpg"}
    assert File.read!(path) == context.bytes
    assert File.dir?(Path.join(context.media, ".stfolder"))
    assert Pleroma.Config.get([Upload, :uploader]) == Local
  end

  test "destructive migration requires explicit replicated-root acknowledgement", context do
    path = put(context, "safe.jpg")

    assert_raise Mix.Error, ~r/replicated_media_delete_requires_confirmation/, fn ->
      run(["--delete", "--yes"])
    end

    assert File.read!(path) == context.bytes
  end

  test "replica deletion acknowledgement cannot be supplied without delete", context do
    path = put(context, "safe.jpg")

    assert_raise Mix.Error, ~r/requires --delete/, fn ->
      run(["--allow-replicated-delete"])
    end

    assert File.read!(path) == context.bytes
  end

  test "lossy S3 filename aliases are refused before overwriting a safe key", context do
    safe = put(context, "my-photo.jpg")
    unsafe = put(context, "my photo.jpg")
    owner = self()

    # Acknowledge every attempted write. An unexpected mock exception would
    # otherwise be swallowed by migration and resemble a deliberate refusal.
    stub(Pleroma.Uploaders.S3.ExAwsMock, :request, fn operation ->
      send(owner, {:stored_key, operation.path})
      {:ok, :ok}
    end)

    assert_raise Mix.Error, ~r/failed local sources were retained/, fn -> run([]) end
    assert_receive {:stored_key, "my-photo.jpg"}
    refute_receive {:stored_key, _other}
    assert File.read!(safe) == context.bytes
    assert File.read!(unsafe) == context.bytes
  end

  test "lossy sources survive an explicitly destructive private migration", context do
    unsafe = put(context, "my photo.jpg")
    owner = self()

    stub(Pleroma.Uploaders.S3.ExAwsMock, :request, fn operation ->
      send(owner, {:unexpected_write, operation.path})
      {:ok, :ok}
    end)

    assert_raise Mix.Error, ~r/failed local sources were retained/, fn ->
      run(["--delete", "--allow-replicated-delete", "--yes"])
    end

    refute_receive {:unexpected_write, _key}
    assert File.read!(unsafe) == context.bytes
    assert File.dir?(Path.join(context.media, ".stfolder"))
  end

  test "a cloud request failure cannot consume the intact local source", context do
    path = put(context, "safe.jpg")
    expect(Pleroma.Uploaders.S3.ExAwsMock, :request, fn _operation -> {:error, :unavailable} end)

    assert_raise Mix.Error, ~r/failed local sources were retained/, fn ->
      run(["--delete", "--allow-replicated-delete", "--yes"])
    end

    assert File.read!(path) == context.bytes
    assert Pleroma.Config.get([Upload, :uploader]) == Local
  end

  defp put(context, name) do
    path = Path.join(context.media, name)
    File.write!(path, context.bytes)
    path
  end

  defp run(options) do
    with_mock Mix.Pleroma, [:passthrough], start_pleroma: fn -> :ok end do
      Mix.Tasks.Pleroma.Uploads.run(["migrate_local", "S3" | options])
    end
  end
end

# end of uploads_storage_policy_test.exs
