# Unfathomably translation contract tests
# File: translation_input_cache_test.exs
# Purpose: Verify total scalar input handling and configured-provider cache identity.
# Responsibilities: Invalid input, disabled providers, and non-aliasing cache keys.
# This file does not contact translation services or change language policy.

defmodule Pleroma.Language.TranslationInputCacheTest do
  use Pleroma.Web.ConnCase

  alias Pleroma.Language.Translation

  defmodule FirstProvider do
    def configured?, do: true

    def translate(text, source, target) do
      {:ok,
       %{
         content: "first #{text} #{inspect(source)} #{inspect(target)}",
         detected_source_language: source,
         provider: "first"
       }}
    end
  end

  defmodule SecondProvider do
    def configured?, do: true

    def translate(text, source, _target) do
      {:ok, %{content: "second #{text}", detected_source_language: source, provider: "second"}}
    end
  end

  defmodule DisabledProvider do
    def configured?, do: false
    def translate(_text, _source, _target), do: raise("A disabled provider must not run")
  end

  setup do: clear_config([Translation, :provider], FirstProvider)

  for {label, target} <- [
        {"nil", nil},
        {"boolean", false},
        {"list", []},
        {"map", %{}},
        {"number", 12},
        {"empty", ""}
      ] do
    test "rejects #{label} target languages" do
      assert {:error, :invalid_request} =
               Translation.translate("invalid target", "en", unquote(Macro.escape(target)))
    end
  end

  for {label, source} <- [{"boolean", true}, {"list", []}, {"map", %{}}, {"number", 12}] do
    test "rejects #{label} source languages" do
      assert {:error, :invalid_request} =
               Translation.translate("invalid source", unquote(Macro.escape(source)), "en")
    end
  end

  for {label, text} <- [{"nil", nil}, {"list", []}, {"map", %{}}, {"number", 12}] do
    test "rejects #{label} content" do
      assert {:error, :invalid_request} =
               Translation.translate(unquote(Macro.escape(text)), "en", "fr")
    end
  end

  test "keeps nil and empty automatic-source inputs separate" do
    assert {:ok, %{detected_source_language: nil}} =
             Translation.translate("automatic source", nil, "en")

    assert {:ok, %{detected_source_language: ""}} =
             Translation.translate("automatic source", "", "en")
  end

  test "does not alias language values containing cache delimiters" do
    assert {:ok, first} = Translation.translate("delimiter identity", "en/fr", "de")
    assert {:ok, second} = Translation.translate("delimiter identity", "en", "fr/de")
    refute first.content == second.content
  end

  test "does not reuse a different provider's cached translation" do
    assert {:ok, %{provider: "first"}} = Translation.translate("provider identity", "en", "fr")
    clear_config([Translation, :provider], SecondProvider)
    assert {:ok, %{provider: "second"}} = Translation.translate("provider identity", "en", "fr")
  end

  test "does not serve a cached result from a disabled provider" do
    clear_config([Translation, :provider], DisabledProvider)

    key =
      {:translation, DisabledProvider, "en", "fr",
       :crypto.hash(:sha256, "disabled cache") |> Base.encode64()}

    Cachex.put(:translations_cache, key, %{content: "stale result", provider: "disabled"})

    assert {:error, :not_found} = Translation.translate("disabled cache", "en", "fr")
  end

  test "returns not found when no provider is configured" do
    clear_config([Translation, :provider], nil)
    assert {:error, :not_found} = Translation.translate("missing provider", nil, "en")
  end
end

# end of translation_input_cache_test.exs
