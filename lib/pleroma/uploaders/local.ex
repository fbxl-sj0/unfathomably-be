# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# Unfathomably local.ex: Adapt the configured local media root to the uploader
# contract. LocalStore owns atomic filesystem publication and path checks;
# this adapter does not select cloud storage or manage HA replication.

defmodule Pleroma.Uploaders.Local do
  @behaviour Pleroma.Uploaders.Uploader

  alias Pleroma.Uploaders.LocalStore

  @impl true
  def get_file(_) do
    {:ok, {:static_dir, upload_path()}}
  end

  @impl true
  def put_file(upload) do
    upload_path()
    |> LocalStore.put_file(upload.path, upload.tempfile)
    |> uploader_result()
  end

  def upload_path do
    Pleroma.Config.get!([__MODULE__, :uploads])
  end

  @impl true
  def delete_file(path) do
    upload_path()
    |> LocalStore.delete_file(path)
    |> uploader_result()
  end

  defp uploader_result(:ok), do: :ok
  defp uploader_result({:error, reason}), do: {:error, to_string(reason)}
end

# End of local.ex
