# Unfathomably rich-media storage
# File: card_fields_test.exs
# Purpose: Prove preview JSONB text, identifier and dimension contracts.
# Responsibilities: Boundary validation without database or network side effects.
# Does not exercise browser layout or remote HTML fetching.

defmodule Pleroma.Web.RichMedia.CardFieldsTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.RichMedia.CardFields

  test "cleans declared display text without changing other JSON metadata" do
    fields = %{
      "title" => "Good" <> <<0>> <> " title",
      "description" => "First" <> <<0>> <> "\nSecond",
      "author_name" => "A" <> <<0>> <> "uthor",
      "provider_name" => "Pro" <> <<0>> <> "vider",
      "site_name" => "Site" <> <<0>>,
      "extra" => [%{"enabled" => true, "count" => 7, "label" => "unchanged"}, nil]
    }

    assert {:ok, normalized} = CardFields.normalize(fields)
    assert normalized["title"] == "Good title"
    assert normalized["description"] == "First\nSecond"
    assert normalized["author_name"] == "Author"
    assert normalized["provider_name"] == "Provider"
    assert normalized["site_name"] == "Site"
    assert normalized["extra"] == fields["extra"]
  end

  test "a literal JSON escape description is not mistaken for a decoded NUL" do
    fields = %{"title" => "The literal \\u0000 escape"}
    assert {:ok, ^fields} = CardFields.normalize(fields)
  end

  test "preserves signed URLs and encoded identifiers byte for byte" do
    url = "https://example.com/path%2Fpart?signature=A%2BB&token=%00"
    fields = %{"title" => "Signed", "url" => url, "image" => url}
    assert {:ok, ^fields} = CardFields.normalize(fields)
  end

  test "optional empty URLs remain empty while a null page identifier is rejected" do
    assert {:ok, %{"title" => "Title", "author_url" => "", "provider_url" => nil}} =
             CardFields.normalize(%{
               "title" => "Title",
               "author_url" => "",
               "provider_url" => nil
             })

    assert {:error, :invalid_metadata} = CardFields.normalize(%{"title" => "Title", "url" => nil})
  end

  for {label, fields} <- [
        {"display UTF-8", %{"title" => <<255>>}},
        {"nontext display", %{"title" => %{"unexpected" => "map"}}},
        {"NUL key", %{"title" => "Title", ("bad" <> <<0>>) => "value"}},
        {"nested NUL", %{"title" => "Title", "extra" => [%{"value" => <<0>>}]}},
        {"nested UTF-8", %{"title" => "Title", "extra" => [%{"value" => <<255>>}]}},
        {"non-JSON leaf", %{"title" => "Title", "extra" => {1, 2}}},
        {"tuple containing NUL", %{"title" => "Title", "extra" => {"hidden" <> <<0>>}}},
        {"page URL control", %{"title" => "Title", "url" => "https://example.com/a\nb"}},
        {"image URL NUL", %{"title" => "Title", "image" => "https://example.com/a" <> <<0>>}},
        {"provider URL space",
         %{"title" => "Title", "provider_url" => "https://example.com/a b"}},
        {"nonstring JSON key", %{"title" => "Title", :unknown => "value"}}
      ] do
    @fields fields
    test "rejects #{label} rather than persisting or rewriting it" do
      assert {:error, :invalid_metadata} = CardFields.normalize(@fields)
    end
  end

  for {value, expected} <- [
        {1920, 1920},
        {"1920", 1920},
        {" 1920 ", 1920},
        {"001920", 1920},
        {2_147_483_647, 2_147_483_647},
        {10.0, 10},
        {nil, nil},
        {0, nil},
        {-1, nil},
        {"1e3", nil},
        {2_147_483_648, nil},
        {2.5, nil},
        {%{}, nil},
        {"18px", nil}
      ] do
    @value value
    @expected expected
    test "normalizes optional dimension #{inspect(value)} without discarding the card" do
      assert {:ok, fields} = CardFields.normalize(%{"title" => "Title", "width" => @value})
      assert fields["title"] == "Title"
      assert fields["width"] == @expected
      assert Map.has_key?(fields, "width") == not is_nil(@expected)
    end
  end

  test "uses the same integer contract for all common preview dimension aliases" do
    fields =
      Map.new(~w[width height image:width image:height image_width image_height], &{&1, "640"})

    assert {:ok, normalized} = CardFields.normalize(fields)
    assert Enum.all?(normalized, fn {_key, value} -> value == 640 end)
  end

  test "honors the JSONB numeric boundary without imposing a bigint limit" do
    supported = Integer.pow(10, 131_071)
    overflow = supported * 10

    for value <- [supported, -supported] do
      fields = %{"title" => "Title", "extra" => value}
      assert {:ok, ^fields} = CardFields.normalize(fields)
    end

    for value <- [overflow, -overflow] do
      assert {:error, :invalid_metadata} =
               CardFields.normalize(%{"title" => "Title", "extra" => value})
    end
  end

  test "drops oversized integer strings without parsing them" do
    assert {:ok, %{"title" => "Title"}} =
             CardFields.normalize(%{"title" => "Title", "height" => String.duplicate("1", 100)})
  end

  test "rejects non-map metadata and unsafe page URL input" do
    for fields <- [nil, [], "text"] do
      assert {:error, :invalid_metadata} = CardFields.normalize(fields)
    end

    for url <- [nil, "", <<255>>, "https://example.com/" <> <<0>>, "https://example.com/a\tb"] do
      refute CardFields.valid_url?(url)
    end
  end
end

# end of card_fields_test.exs
