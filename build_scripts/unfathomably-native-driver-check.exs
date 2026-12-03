#
# Project: Unfathomably release tooling
# ------------------------------------------------------------
#
# File: unfathomably-native-driver-check.exs
#
# Purpose:
#
#   Load and unload the freshly built syslog Erlang driver without starting
#   the application or its database dependencies.
#
# Responsibilities:
#
#   * validate the driver file, name, and expected SHA-256 digest
#   * exercise Erlang's external driver loader in a fresh VM
#   * report the successful load and unload result
#
# This file intentionally does NOT contain:
#
#   * application startup or database access
#   * network requests or production configuration
#   * driver compilation or release packaging
#

defmodule Unfathomably.NativeDriverCheck do
  @moduledoc false

  def run([driver_path]) do
    expected_hash = System.get_env("UNFATHOMABLY_EXPECTED_DRIVER_SHA256")
    unless is_binary(expected_hash) and Regex.match?(~r/\A[0-9a-f]{64}\z/, expected_hash) do
      raise "UNFATHOMABLY_EXPECTED_DRIVER_SHA256 must be a lowercase SHA-256 digest"
    end

    driver_path = Path.expand(driver_path)
    case File.lstat(driver_path) do
      {:ok, %File.Stat{type: :regular}} -> :ok
      {:ok, _file_type} -> raise "native driver must be a regular file, not a symlink: #{driver_path}"
      {:error, reason} -> raise "native driver is unavailable: #{inspect(reason)}"
    end

    driver_name = Path.basename(driver_path, Path.extname(driver_path))
    unless driver_name == "syslog_drv" do
      raise "unexpected native driver name: #{driver_name}"
    end

    driver_bytes = File.read!(driver_path)
    actual_hash = :crypto.hash(:sha256, driver_bytes) |> Base.encode16(case: :lower)
    unless actual_hash == expected_hash do
      raise "native driver hash changed before load: #{actual_hash}"
    end

    driver_directory = driver_path |> Path.dirname() |> String.to_charlist()
    driver_name = String.to_charlist(driver_name)

    case :erl_ddll.load_driver(driver_directory, driver_name) do
      :ok ->
        case :erl_ddll.unload_driver(driver_name) do
          :ok ->
            IO.puts("native_driver_load_unload=PASS sha256=#{actual_hash}")

          {:error, reason} ->
            raise "native driver unload failed: #{inspect(reason)}"
        end

      {:error, reason} ->
        raise "native driver load failed: #{inspect(reason)}"
    end
  end

  def run(_arguments) do
    raise "usage: unfathomably-native-driver-check.exs /path/to/syslog_drv.so"
  end
end

Unfathomably.NativeDriverCheck.run(System.argv())

# end of unfathomably-native-driver-check.exs
