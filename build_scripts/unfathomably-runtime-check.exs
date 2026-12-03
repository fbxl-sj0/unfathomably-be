# Project: Unfathomably BE
# File: unfathomably-runtime-check.exs
# Purpose: Check functional runtime dependencies before a deployed node starts.
# Responsibilities: Check selector parsing and ActivityStreams date-time handling.
# This file does not start the application, access the database or use HTTP.
# Run with mix run --no-start --no-compile --no-deps-check followed by this path.

case Pleroma.ApplicationRequirements.check_html_parser!(:ok) do
  :ok -> Mix.shell().info("Runtime HTML selector check passed")
  {:error, message} -> Mix.raise(message)
end

# These casts exercise the compiled BEAM code without starting the application
# or opening a database connection during the rolling deployment.
date_time_cases = [
  {"2004-04-12T13:20", {:ok, "2004-04-12T13:20:00Z"}},
  {"2004-04-12T13:20-05:00", {:ok, "2004-04-12T18:20:00Z"}},
  {"2004-04-12T13:20.5Z", {:ok, "2004-04-12T13:20:00.5Z"}},
  {"2004-02-31T13:20", :error}
]

Enum.each(date_time_cases, fn {value, expected} ->
  actual = Pleroma.EctoType.ActivityPub.ObjectValidators.DateTime.cast(value)

  if actual != expected do
    Mix.raise("ActivityStreams date-time check failed for #{value}: #{inspect(actual)}")
  end
end)

Mix.shell().info("Runtime ActivityStreams date-time check passed")

# end of unfathomably-runtime-check.exs
