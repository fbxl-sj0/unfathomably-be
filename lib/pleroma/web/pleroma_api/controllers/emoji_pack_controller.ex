# Pleroma: A lightweight social networking server
# Copyright Â© 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: emoji_pack_controller.ex
# Purpose: Expose emoji pack operations and distinguish client, peer and local failures.
# Owns API responses, not archive decoding or filesystem publication.

defmodule Pleroma.Web.PleromaAPI.EmojiPackController do
  use Pleroma.Web, :controller

  alias Pleroma.Emoji.Pack

  plug(Pleroma.Web.ApiSpec.CastAndValidate)

  plug(
    Pleroma.Web.Plugs.OAuthScopesPlug,
    %{scopes: ["admin:write"]}
    when action in [
           :import_from_filesystem,
           :remote,
           :download,
           :download_zip,
           :create,
           :update,
           :delete
         ]
  )

  plug(:skip_auth when action in [:index, :archive, :show])

  defdelegate open_api_operation(action), to: Pleroma.Web.ApiSpec.PleromaEmojiPackOperation

  def remote(conn, params) do
    with {:ok, packs} <-
           Pack.list_remote(url: params.url, page_size: params.page_size, page: params.page) do
      json(conn, packs)
    else
      {:error, error} -> remote_error(conn, error)
    end
  end

  def index(conn, params) do
    emoji_path =
      [:instance, :static_dir]
      |> Pleroma.Config.get!()
      |> Path.join("emoji")

    with {:ok, packs, count} <- Pack.list_local(page: params.page, page_size: params.page_size) do
      json(conn, %{packs: packs, count: count})
    else
      {:error, :create_dir, e} ->
        conn
        |> put_status(:internal_server_error)
        |> json(%{error: "Failed to create the emoji pack directory at #{emoji_path}: #{e}"})

      {:error, :ls, e} ->
        conn
        |> put_status(:internal_server_error)
        |> json(%{
          error: "Failed to get the contents of the emoji pack directory at #{emoji_path}: #{e}"
        })
    end
  end

  def show(conn, %{name: name, page: page, page_size: page_size}) do
    name = String.trim(name)

    with {:ok, pack} <- Pack.show(name: name, page: page, page_size: page_size) do
      json(conn, pack)
    else
      {:error, :enoent} ->
        conn
        |> put_status(:not_found)
        |> json(%{error: "Pack #{name} does not exist"})

      {:error, :empty_values} ->
        conn
        |> put_status(:bad_request)
        |> json(%{error: "pack name cannot be empty"})

      {:error, :invalid_pack} ->
        conn
        |> put_status(:internal_server_error)
        |> json(%{error: "Pack #{name} has an invalid manifest; its files have not been changed"})

      {:error, error} ->
        error_message =
          add_posix_error(
            "Failed to get the contents of the `#{name}` pack.",
            error
          )

        conn
        |> put_status(:internal_server_error)
        |> json(%{error: error_message})
    end
  end

  def archive(conn, %{name: name}) do
    with {:ok, archive} <- Pack.get_archive(name) do
      send_download(conn, {:binary, archive}, filename: "#{name}.zip")
    else
      {:error, :cant_download} ->
        conn
        |> put_status(:forbidden)
        |> json(%{
          error:
            "Pack #{name} cannot be downloaded from this instance, either pack sharing was disabled for this pack or some files are missing"
        })

      {:error, :enoent} ->
        conn
        |> put_status(:not_found)
        |> json(%{error: "Pack #{name} does not exist"})
    end
  end

  def download(%{body_params: %{"url" => url, "name" => name} = params} = conn, _) do
    download(%{conn | body_params: %{url: url, name: name, as: params["as"]}}, %{})
  end

  def download(%{body_params: %{url: url, name: name} = params} = conn, _) do
    with {:ok, _pack} <- Pack.download(name, url, Map.get(params, :as)) do
      json(conn, "ok")
    else
      {:error, error} -> remote_error(conn, error)
    end
  end

  def download_zip(%{body_params: params} = conn, _) do
    name = Map.get(params, :name)

    with :ok <- Pack.download_zip(name, params) do
      json(conn, "ok")
    else
      {:error, {:file_error, _} = error} ->
        remote_error(conn, error)

      {:error, :pack_transaction_conflict} ->
        remote_error(conn, :pack_transaction_conflict)

      {:error, error} when is_binary(error) ->
        conn
        |> put_status(:bad_request)
        |> json(%{error: error})
    end
  end

  def create(conn, %{name: name}) do
    name = String.trim(name)

    with {:ok, _pack} <- Pack.create(name) do
      json(conn, "ok")
    else
      {:error, :eexist} ->
        conn
        |> put_status(:conflict)
        |> json(%{error: "A pack named \"#{name}\" already exists"})

      {:error, :empty_values} ->
        conn
        |> put_status(:bad_request)
        |> json(%{error: "pack name cannot be empty"})

      {:error, error} ->
        error_message =
          add_posix_error(
            "Unexpected error occurred while creating pack.",
            error
          )

        conn
        |> put_status(:internal_server_error)
        |> json(%{error: error_message})
    end
  end

  def delete(conn, %{name: name}) do
    name = String.trim(name)

    with {:ok, deleted} when deleted != [] <- Pack.delete(name) do
      json(conn, "ok")
    else
      {:ok, []} ->
        conn
        |> put_status(:not_found)
        |> json(%{error: "Pack #{name} does not exist"})

      {:error, :empty_values} ->
        conn
        |> put_status(:bad_request)
        |> json(%{error: "pack name cannot be empty"})

      {:error, error, _} ->
        error_message = add_posix_error("Couldn't delete the `#{name}` pack", error)

        conn
        |> put_status(:internal_server_error)
        |> json(%{error: error_message})
    end
  end

  def update(%{body_params: %{"metadata" => metadata}} = conn, %{name: name}) do
    update(%{conn | body_params: %{metadata: metadata}}, %{name: name})
  end

  def update(%{body_params: %{metadata: metadata}} = conn, %{name: name}) do
    with {:ok, pack} <- Pack.update_metadata(name, metadata) do
      json(conn, pack.pack)
    else
      {:error, :incomplete} ->
        conn
        |> put_status(:bad_request)
        |> json(%{error: "The fallback archive does not have all files specified in pack.json"})

      {:error, :invalid_metadata} ->
        conn
        |> put_status(:bad_request)
        |> json(%{
          error: "Pack metadata must be an object with an optional HTTP or HTTPS fallback URL"
        })

      {:error, error} when error in [:invalid_url, :download_failed] ->
        remote_error(conn, error)

      {:error, error} ->
        error_message =
          add_posix_error(
            "Unexpected error occurred while updating pack metadata.",
            error
          )

        conn
        |> put_status(:internal_server_error)
        |> json(%{error: error_message})
    end
  end

  def import_from_filesystem(conn, _params) do
    with {:ok, names} <- Pack.import_from_filesystem() do
      json(conn, names)
    else
      {:error, :no_read_write} ->
        conn
        |> put_status(:internal_server_error)
        |> json(%{error: "Error: emoji pack directory must be writable"})

      {:error, _} ->
        conn
        |> put_status(:internal_server_error)
        |> json(%{error: "Error accessing emoji pack directory"})
    end
  end

  defp add_posix_error(msg, error) do
    [msg, Pleroma.Utils.posix_error_message(error)]
    |> Enum.join(" ")
    |> String.trim()
  end

  defp remote_error(conn, error) do
    {status, message} =
      case error do
        :not_shareable ->
          {:bad_request, "The requested instance does not support sharing emoji packs"}

        :invalid_url ->
          {:bad_request, "The instance URL must be an HTTP or HTTPS URL without credentials"}

        :invalid_pack_name ->
          {:bad_request, "Pack name must be a single directory name"}

        :invalid_checksum ->
          {:bad_gateway, "SHA256 for the pack doesn't match the one sent by the server"}

        :invalid_remote_response ->
          {:bad_gateway, "The remote instance returned an invalid emoji pack response"}

        :invalid_remote_pack ->
          {:bad_gateway, "The remote instance returned an invalid emoji pack inventory"}

        :invalid_archive ->
          {:bad_gateway, "The remote archive is invalid or missing declared files"}

        :download_failed ->
          {:bad_gateway, "Could not download the remote emoji pack"}

        :pack_transaction_conflict ->
          {:internal_server_error,
           "An interrupted emoji pack update could not be recovered safely; files were retained"}

        {:file_error, reason} ->
          {:internal_server_error, add_posix_error("Could not install the emoji pack.", reason)}

        reason when is_binary(reason) ->
          {:bad_gateway, reason}

        reason when is_atom(reason) ->
          {:internal_server_error, add_posix_error("Could not install the emoji pack.", reason)}

        _other ->
          {:internal_server_error, "Could not install the emoji pack"}
      end

    conn |> put_status(status) |> json(%{error: message})
  end
end

# end of emoji_pack_controller.ex
