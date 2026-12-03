# Project: Unfathomably diagnostics
# File: logger_metadata_configuration_test.exs
# Purpose: Preserve bounded Nostr rejection evidence in configured formatters.
# Does not publish events, expose content or reconfigure the running logger.

defmodule Pleroma.LoggerMetadataConfigurationTest do
  use ExUnit.Case, async: false

  test "bounded Nostr event shapes remain configured for both logger backends" do
    for backend <- [:console, :ex_syslogger] do
      metadata = Application.fetch_env!(:logger, backend) |> Keyword.fetch!(:metadata)
      assert :events in metadata
    end
  end
end

# end of logger_metadata_configuration_test.exs
