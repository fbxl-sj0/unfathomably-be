# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Captcha.Kocaptcha do
  alias Pleroma.Captcha.Service
  @behaviour Service

  @answer_pattern ~r/\A[0-9a-fA-F]{32}\z/

  @impl Service
  def new do
    endpoint = Pleroma.Config.get!([__MODULE__, :endpoint])

    case Pleroma.HTTP.get(endpoint <> "/new") do
      {:error, _} ->
        %{error: :kocaptcha_service_unavailable}

      {:ok, %{status: 200, body: body}} ->
        decode_challenge(endpoint, body)

      {:ok, _response} ->
        %{error: :kocaptcha_service_unavailable}
    end
  end

  @impl Service
  def validate(_token, captcha, answer_data)
      when is_binary(captcha) and is_binary(answer_data) do
    # Here the token is unused, because the unencrypted captcha answer is just passed to method
    if :crypto.hash(:md5, captcha) |> Base.encode16() == String.upcase(answer_data),
      do: :ok,
      else: {:error, :invalid}
  end

  def validate(_token, _captcha, _answer_data), do: {:error, :invalid}

  defp decode_challenge(endpoint, body) do
    with {:ok, response} when is_map(response) <- Jason.decode(body),
         token when is_binary(token) and token != "" and byte_size(token) <= 256 <-
           response["token"],
         image_path when is_binary(image_path) and byte_size(image_path) in 1..2048 <-
           response["url"],
         answer when is_binary(answer) <- response["md5"],
         true <- Regex.match?(@answer_pattern, answer),
         {:ok, url} <- challenge_url(endpoint, image_path) do
      %{
        type: :kocaptcha,
        token: token,
        url: url,
        answer_data: answer,
        seconds_valid: Pleroma.Config.get([Pleroma.Captcha, :seconds_valid])
      }
    else
      _ -> %{error: :kocaptcha_service_unavailable}
    end
  end

  defp challenge_url(endpoint, image_path) do
    base = URI.parse(endpoint)
    image = URI.parse(image_path)
    image_path_only = image.path || ""

    valid_base? = base.scheme in ["http", "https"] and is_binary(base.host)

    valid_image_path? =
      is_nil(image.scheme) and is_nil(image.host) and String.starts_with?(image_path_only, "/") and
        not String.starts_with?(image_path_only, "//") and
        not String.contains?(image_path_only, ["\\", "\r", "\n"])

    if valid_base? and valid_image_path? do
      {:ok, String.trim_trailing(endpoint, "/") <> image_path}
    else
      :error
    end
  end
end
