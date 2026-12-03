# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# mogrify.ex: Build configured image operations without executing the library's
# unconfined in-place writer. MediaTransform owns confinement and atomic commit.

defmodule Pleroma.Upload.Filter.Mogrify do
  @behaviour Pleroma.Upload.Filter

  alias Pleroma.Helpers.MediaTransform

  @type conversion :: action :: String.t() | {action :: String.t(), opts :: String.t()}
  @type conversions :: conversion() | [conversion()]

  def filter(%Pleroma.Upload{tempfile: file, content_type: "image" <> _}) do
    try do
      case do_filter(file, Pleroma.Config.get!([__MODULE__, :args])) do
        :ok -> {:ok, :filtered}
        {:error, _} = error -> error
      end
    rescue
      e in [ErlangError, ArgumentError, FunctionClauseError] ->
        {:error, "#{__MODULE__}: #{inspect(e)}"}
    end
  end

  def filter(_), do: {:ok, :noop}

  def do_filter(file, filters) do
    %Mogrify.Image{path: Path.expand(file), ext: Path.extname(file)}
    |> mogrify_filter(filters)
    |> then(&MediaTransform.mogrify(file, &1.operations))
  end

  defp mogrify_filter(mogrify, nil), do: mogrify

  defp mogrify_filter(mogrify, [filter | rest]) do
    mogrify
    |> mogrify_filter(filter)
    |> mogrify_filter(rest)
  end

  defp mogrify_filter(mogrify, []), do: mogrify

  defp mogrify_filter(mogrify, {action, options}) do
    Mogrify.custom(mogrify, action, options)
  end

  defp mogrify_filter(mogrify, action) when is_binary(action) do
    Mogrify.custom(mogrify, action)
  end
end

# end of mogrify.ex
