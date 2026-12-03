# Pleroma: A lightweight social networking server
# Copyright (c) 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.ObjectValidators.PollOption do
  @moduledoc """
  Normalizes the plain-text names shared by Question options and Answer votes.

  Some ActivityPub producers HTML-escape poll labels even though `name` is a
  plain-text property. Decoding harmless entities in both validators keeps a
  remote vote comparable with the option it selects. Markup-looking characters
  remain ordinary text and must never be interpreted as HTML here.
  """

  def normalize_name(name) when is_binary(name), do: HtmlEntities.decode(name)
  def normalize_name(name), do: name

  def validate_name(changeset, field \\ :name) do
    Ecto.Changeset.validate_change(changeset, field, fn ^field, name ->
      if plain_text_name?(name), do: [], else: [{field, "must be plain text"}]
    end)
  end

  defp plain_text_name?(name) when is_binary(name), do: String.valid?(name)
  defp plain_text_name?(_name), do: false
end

# end of poll_option.ex
