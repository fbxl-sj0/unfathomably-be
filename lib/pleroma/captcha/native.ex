# Project: Unfathomably native captcha provider
# File: native.ex
# Purpose: Convert native image challenges into the captcha service contract.
# Responsibilities: Challenge metadata and nonempty textual answer validation.
# Token binding, expiry and registration authorization belong to the wrapper.
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Captcha.Native do
  alias Pleroma.Captcha.Service
  @behaviour Service

  @impl Service
  def new do
    case Captcha.get() do
      :error ->
        %{error: :captcha_error}

      {:ok, answer_data, img_binary} ->
        # Captcha.get/0 emits GIF89a bytes, so the data URL must not claim PNG.
        %{
          type: :native,
          token: token(),
          url: "data:image/gif;base64," <> Base.encode64(img_binary),
          answer_data: answer_data,
          seconds_valid: Pleroma.Config.get([Pleroma.Captcha, :seconds_valid])
        }
    end
  end

  @impl Service
  def validate(_token, captcha, captcha) when is_binary(captcha) and captcha != "", do: :ok
  def validate(_token, _captcha, _answer), do: {:error, :invalid}

  defp token do
    10
    |> :crypto.strong_rand_bytes()
    |> Base.url_encode64(padding: false)
  end
end

# end of native.ex
