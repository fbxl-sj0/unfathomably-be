# Unfathomably HTTP retry timing
# File: retry_after.ex
# Purpose: Interpret bounded HTTP Retry-After headers for existing callers.
# Responsibilities: Parse delay seconds and HTTP dates without unbounded input or delay.
# Does not issue requests, own cooldown state, or retry application work.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.HTTP.RetryAfter do
  # Retry a missing/malformed hint after one minute. Never busy-loop or retain a
  # stale notification indefinitely because a peer supplied an enormous delay.
  @default_seconds 60
  @maximum_seconds 86_400
  @maximum_header_bytes 128

  # The transport supplies a header list, but direct callers can pass malformed
  # containers or bytes. Inspect a bounded prefix and keep those failures local.
  def seconds(headers, now \\ DateTime.utc_now())

  def seconds(headers, %DateTime{} = now) when is_list(headers) do
    value =
      headers
      |> Enum.take(64)
      |> Enum.find_value(fn
        {name, value}
        when is_binary(name) and is_binary(value) and byte_size(name) <= @maximum_header_bytes ->
          if String.valid?(name) and String.downcase(name) == "retry-after", do: value

        _ ->
          nil
      end)

    parse(value, now)
  end

  def seconds(_headers, _now), do: @default_seconds

  defp parse(value, now) when is_binary(value) and byte_size(value) <= @maximum_header_bytes do
    value = String.trim(value)

    if Regex.match?(~r/\A[0-9]+\z/, value) do
      value |> String.to_integer() |> bounded_seconds()
    else
      # OTP's HTTP parser accepts the standard HTTP-date forms. Validate the
      # resulting calendar value before comparing it with the UTC clock.
      with {{_, _, _}, {_, _, _}} = date <-
             :httpd_util.convert_request_date(String.to_charlist(value)),
           {:ok, naive} <- NaiveDateTime.from_erl(date),
           {:ok, target} <- DateTime.from_naive(naive, "Etc/UTC") do
        target |> DateTime.diff(now) |> bounded_seconds()
      else
        _ -> @default_seconds
      end
    end
  rescue
    ArgumentError -> @default_seconds
  catch
    _, _ -> @default_seconds
  end

  defp parse(_value, _now), do: @default_seconds
  defp bounded_seconds(seconds), do: seconds |> max(1) |> min(@maximum_seconds)
end

# end of retry_after.ex
