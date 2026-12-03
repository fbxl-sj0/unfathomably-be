# Unfathomably translation metadata contracts
# File: translation_metadata_authority_test.exs
# Purpose: Keep cached capabilities subordinate to current provider settings.
# Responsibilities: Disabled providers, cache identity and language direction.
# This file does not contact external translation services or edit post content.

defmodule Pleroma.Language.TranslationMetadataAuthorityTest do
  use Pleroma.Web.ConnCase

  alias Pleroma.Language.Translation

  defmodule FirstProvider do
    def name, do: "shared-catalogue-name"
    def configured?, do: Pleroma.Config.get([__MODULE__, :enabled], true)

    def supported_languages(type) do
      send(self(), {:catalogue_fetch, __MODULE__, type})
      {:ok, [if(type == :source, do: "en", else: "fr")]}
    end

    def languages_matrix do
      send(self(), {:catalogue_fetch, __MODULE__, :matrix})
      {:ok, %{"en" => ["fr"]}}
    end
  end

  defmodule SecondProvider do
    def name, do: "shared-catalogue-name"
    def configured?, do: true
    def supported_languages(_type), do: {:ok, ["de"]}
    def languages_matrix, do: {:ok, %{"de" => ["es"]}}
  end

  setup do
    clear_config([Translation, :provider], FirstProvider)
    clear_config([FirstProvider, :enabled], true)

    keys = [
      {:translation_languages, FirstProvider, :source},
      {:translation_languages, FirstProvider, :target},
      {:translation_languages, SecondProvider, :source},
      {:translation_languages, SecondProvider, :target},
      {:translation_languages_matrix, FirstProvider},
      {:translation_languages_matrix, SecondProvider},
      "source_languages/shared-catalogue-name",
      "target_languages/shared-catalogue-name",
      "languages_matrix/shared-catalogue-name"
    ]

    Enum.each(keys, &Cachex.del(:translations_cache, &1))
    on_exit(fn -> Enum.each(keys, &Cachex.del(:translations_cache, &1)) end)
    :ok
  end

  for type <- [:source, :target] do
    test "disabled provider cannot serve cached #{type} languages" do
      type = unquote(type)
      assert {:ok, _languages} = Translation.supported_languages(type)
      assert_received {:catalogue_fetch, FirstProvider, ^type}
      clear_config([FirstProvider, :enabled], false)

      assert {:error, :not_found} = Translation.supported_languages(type)
      refute_received {:catalogue_fetch, _, _}
    end

    test "same-named providers have separate #{type} language caches" do
      type = unquote(type)
      assert {:ok, _languages} = Translation.supported_languages(type)
      clear_config([Translation, :provider], SecondProvider)
      assert {:ok, ["de"]} = Translation.supported_languages(type)
    end
  end

  test "disabled provider cannot serve a cached language matrix" do
    assert {:ok, %{"en" => ["fr"]}} = Translation.languages_matrix()
    assert_received {:catalogue_fetch, FirstProvider, :matrix}
    clear_config([FirstProvider, :enabled], false)

    assert {:error, :not_found} = Translation.languages_matrix()
    refute_received {:catalogue_fetch, _, _}
  end

  test "same-named providers have separate language matrices" do
    assert {:ok, %{"en" => ["fr"]}} = Translation.languages_matrix()
    clear_config([Translation, :provider], SecondProvider)
    assert {:ok, %{"de" => ["es"]}} = Translation.languages_matrix()
  end

  test "source and target lists remain independent and cache enabled results" do
    assert {:ok, ["en"]} = Translation.supported_languages(:source)
    assert {:ok, ["fr"]} = Translation.supported_languages(:target)
    assert_received {:catalogue_fetch, FirstProvider, :source}
    assert_received {:catalogue_fetch, FirstProvider, :target}
    assert {:ok, ["en"]} = Translation.supported_languages(:source)
    assert {:ok, ["fr"]} = Translation.supported_languages(:target)
    refute_received {:catalogue_fetch, _, _}
  end

  test "missing providers do not advertise cached capabilities" do
    assert {:ok, _matrix} = Translation.languages_matrix()
    assert {:ok, _languages} = Translation.supported_languages(:target)
    clear_config([Translation, :provider], nil)
    assert {:error, :not_found} = Translation.languages_matrix()
    assert {:error, :not_found} = Translation.supported_languages(:target)
  end
end

# end of translation_metadata_authority_test.exs
