# Project: Unfathomably discovery communications
# File: discovery_inputs.ex
# Purpose: Normalize bounded request inputs shared by provider adapters.
# Responsibilities: Parse complete decimal integers and apply caller-owned limits.
# Does not select providers, issue requests or interpret provider responses.
defmodule Pleroma.Web.ActivityPub.DiscoveryInputs do
  @moduledoc false

  @spec bounded_integer(term(), integer(), integer(), integer()) :: integer()
  def bounded_integer(value, default, minimum, maximum)
      when is_integer(default) and is_integer(minimum) and is_integer(maximum) and
             minimum <= maximum do
    value
    |> integer_or_default(default)
    |> max(minimum)
    |> min(maximum)
  end

  defp integer_or_default(value, _default) when is_integer(value), do: value

  # Query parameters must contain the whole integer. Accepting a numeric
  # prefix would make malformed pagination values depend on the provider.
  defp integer_or_default(value, default) when is_binary(value) do
    case Integer.parse(value) do
      {integer, ""} -> integer
      _ -> default
    end
  end

  defp integer_or_default(_value, default), do: default
end

# end of discovery_inputs.ex
