# Project: Unfathomably captcha service tests
# File: captcha_test.exs
# Purpose: Cover generator output, answer validation and wrapper behavior.
# Responsibilities: Native GIF and malformed-input regressions, with mocked HTTP.
# Does not register users or make production requests.
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.CaptchaTest do
  use Pleroma.DataCase

  import Tesla.Mock

  alias Pleroma.Captcha
  alias Pleroma.Captcha.Kocaptcha
  alias Pleroma.Captcha.Native

  @ets_options [:ordered_set, :private, :named_table, {:read_concurrency, true}]
  setup do: clear_config([Pleroma.Captcha, :enabled])

  describe "Kocaptcha" do
    setup do
      ets_name = Kocaptcha.Ets
      ^ets_name = :ets.new(ets_name, @ets_options)

      mock(fn
        %{method: :get, url: "https://captcha.kotobank.ch/new"} ->
          json(%{
            md5: "63615261b77f5354fb8c4e4986477555",
            token: "afa1815e14e29355e6c8f6b143a39fa2",
            url: "/captchas/afa1815e14e29355e6c8f6b143a39fa2.png"
          })
      end)

      :ok
    end

    test "new and validate" do
      new = Kocaptcha.new()

      token = "afa1815e14e29355e6c8f6b143a39fa2"
      url = "https://captcha.kotobank.ch/captchas/afa1815e14e29355e6c8f6b143a39fa2.png"

      assert %{
               answer_data: answer,
               token: ^token,
               url: ^url,
               type: :kocaptcha,
               seconds_valid: 300
             } = new

      assert Kocaptcha.validate(token, "7oEy8c", answer) == :ok
    end

    test "invalid answer data returns invalid instead of raising" do
      token = "afa1815e14e29355e6c8f6b143a39fa2"
      answer = "63615261b77f5354fb8c4e4986477555"

      assert {:error, :invalid} == Kocaptcha.validate(token, "7oEy8c", nil)
      assert {:error, :invalid} == Kocaptcha.validate(token, nil, answer)
    end
  end

  describe "Native" do
    test "new and validate" do
      new = Native.new()

      assert %{
               answer_data: answer,
               token: token,
               type: :native,
               url: "data:image/gif;base64," <> encoded_image,
               seconds_valid: 300
             } = new

      assert is_binary(answer)
      # Check the actual generator bytes, not just the claimed media type.
      assert <<"GIF89a", _image::binary>> = Base.decode64!(encoded_image)
      assert :ok = Native.validate(token, answer, answer)
      assert {:error, :invalid} == Native.validate(token, answer, answer <> "foobar")
    end

    test "matching malformed values are not native captcha answers" do
      for answer <- [nil, "", false, true, 1, [], %{}] do
        assert {:error, :invalid} = Native.validate("native-input-regression", answer, answer)
      end
    end
  end

  describe "Captcha Wrapper" do
    test "validate" do
      clear_config([Pleroma.Captcha, :enabled], true)

      new = Captcha.new()

      assert %{
               answer_data: answer,
               token: token
             } = new

      assert is_binary(answer)
      assert :ok = Captcha.validate(token, "63615261b77f5354fb8c4e4986477555", answer)
    end

    test "doesn't validate invalid answer" do
      clear_config([Pleroma.Captcha, :enabled], true)

      new = Captcha.new()

      assert %{
               answer_data: answer,
               token: token
             } = new

      assert is_binary(answer)

      assert {:error, :invalid_answer_data} =
               Captcha.validate(token, "63615261b77f5354fb8c4e4986477555", answer <> "foobar")
    end

    test "nil answer_data" do
      clear_config([Pleroma.Captcha, :enabled], true)

      new = Captcha.new()

      assert %{
               answer_data: answer,
               token: token
             } = new

      assert is_binary(answer)

      assert {:error, :invalid_answer_data} =
               Captcha.validate(token, "63615261b77f5354fb8c4e4986477555", nil)
    end
  end
end

# end of captcha_test.exs
