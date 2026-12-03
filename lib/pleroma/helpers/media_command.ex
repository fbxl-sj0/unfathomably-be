# Pleroma: A lightweight social networking server
# Copyright © 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# Unfathomably media_command.ex: Run argument-vector media commands with a
# wall-clock deadline and bounded captured output. Owns the port lifecycle,
# and an explicit read-only Linux sandbox. Does not own upload policy or
# safe replacement of files produced by modifying image filters.

defmodule Pleroma.Helpers.MediaCommand do
  @moduledoc """
  Bounded execution for optional media processing using GNU timeout/gtimeout.

  Commands are executed directly, not interpolated into a shell. The deadline
  covers the entire command, including continuous output. run/3 supplies bounds,
  not isolation; run_readonly/3 additionally confines files and network access
  and prevents decoder child processes while retaining ordinary threads.
  The independent watchdog also expires if the BE closes its port.
  """

  # Metadata output is small; callers producing images explicitly raise this
  # limit. The timeout ceiling prevents an accidental setting from pinning a
  # processing slot for minutes.
  @default_output_bytes 64 * 1024
  @default_timeout 5_000
  @maximum_timeout 30_000

  @spec run(String.t(), [String.t()], keyword()) :: {:ok, binary()} | {:error, term()}
  def run(executable, arguments, options \\ [])

  def run(executable, arguments, options)
      when is_binary(executable) and is_list(arguments) and is_list(options) do
    if Keyword.keyword?(options) and valid_arguments?(arguments) do
      case System.find_executable(executable) do
        nil ->
          {:error, :command_not_found}

        executable ->
          run_guarded(executable, arguments, options)
      end
    else
      {:error, :invalid_command}
    end
  rescue
    exception in [ArgumentError, ErlangError] ->
      {:error, {:command_start_failed, Exception.message(exception)}}
  end

  def run(_executable, _arguments, _options), do: {:error, :invalid_command}

  def timeout_available?, do: is_binary(timeout_executable())

  @doc "Resolves trusted tool symlinks while preserving multi-call argv[0]."
  def executable_info(command, prefix \\ [])

  def executable_info(command, prefix) when is_binary(command) and is_list(prefix) do
    if length(prefix) <= 128 and valid_arguments?(prefix) do
      case System.find_executable(command) do
        path when is_binary(path) ->
          with {:ok, resolved} <- resolve_executable(path, 16) do
            {:ok, resolved, path, prefix}
          end

        _ ->
          {:error, {:command_not_found, command}}
      end
    else
      {:error, :invalid_media_command}
    end
  end

  def executable_info(_command, _prefix), do: {:error, :invalid_media_command}

  # This is for operator-selected tools only. Uploaded files must not use
  # symlink resolution: the sandbox independently rejects their symlinks.
  defp resolve_executable(_path, 0), do: {:error, :media_command_symlink_loop}

  defp resolve_executable(path, remaining) do
    case File.read_link(path) do
      {:ok, target} -> resolve_executable(Path.expand(target, Path.dirname(path)), remaining - 1)
      {:error, :einval} -> {:ok, path}
      {:error, _} = error -> error
    end
  end

  @doc "Checks dependency presence only; the helper --probe qualifies kernel policy."
  def readonly_dependencies_available? do
    :os.type() == {:unix, :linux} and
      is_binary(System.find_executable("python3")) and
      is_binary(System.find_executable("bwrap")) and
      File.regular?(Application.app_dir(:pleroma, "priv/media_sandbox.py"))
  rescue
    ArgumentError -> false
  end

  @doc """
  Runs a host-read-only tool with explicit input-file grants.

  Unlike run/3, this fails closed without Linux namespaces, bubblewrap and Python 3.
  The Python helper clears credentials, denies network and unrelated files,
  and denies decoder child processes. Trusted native drivers launch separately
  filtered leaf codecs. It grants no host output files.
  Optional :scratch_bytes provides at most 256 MiB of private tmpfs for caches.
  """
  @spec run_readonly(String.t(), [String.t()], keyword()) ::
          {:ok, binary()} | {:error, term()}
  def run_readonly(executable, arguments, options \\ [])

  def run_readonly(executable, arguments, options)
      when is_binary(executable) and is_list(arguments) and is_list(options) do
    if Keyword.keyword?(options) and valid_arguments?(arguments) and
         valid_read_paths?(Keyword.get(options, :read_paths, [])) and
         valid_scratch_bytes?(Keyword.get(options, :scratch_bytes, 0)) do
      helper = Application.app_dir(:pleroma, "priv/media_sandbox.py")

      with {:unix, :linux} <- :os.type(),
           python when is_binary(python) <- System.find_executable("python3"),
           command when is_binary(command) <- System.find_executable(executable),
           true <- File.regular?(helper) do
        grants =
          Enum.flat_map(Keyword.get(options, :read_paths, []), &["--read", Path.expand(&1)])

        scratch = ["--scratch-bytes", to_string(Keyword.get(options, :scratch_bytes, 0))]

        case run(
               python,
               ["-I", helper] ++ scratch ++ grants ++ ["--", command | arguments],
               options
             ) do
          {:error, 78} -> {:error, :sandbox_unavailable}
          result -> result
        end
      else
        _ -> {:error, :sandbox_unavailable}
      end
    else
      {:error, :invalid_command}
    end
  rescue
    exception in [ArgumentError, ErlangError] ->
      {:error, {:command_start_failed, Exception.message(exception)}}
  end

  def run_readonly(_executable, _arguments, _options), do: {:error, :invalid_command}

  @spec run_readonly_to_device(String.t(), [String.t()], IO.device(), keyword()) ::
          {:ok, :streamed} | {:error, term()}
  def run_readonly_to_device(executable, arguments, device, options \\ [])

  def run_readonly_to_device(executable, arguments, device, options)
      when is_binary(executable) and is_list(arguments) and is_list(options) do
    if Keyword.keyword?(options) do
      case run_readonly(executable, arguments, Keyword.put(options, :output_device, device)) do
        {:error, {:command_failed, 78, _diagnostic}} -> {:error, :sandbox_unavailable}
        result -> result
      end
    else
      {:error, :invalid_command}
    end
  end

  def run_readonly_to_device(_executable, _arguments, _device, _options),
    do: {:error, :invalid_command}

  defp valid_read_paths?(paths) when is_list(paths) and length(paths) <= 32,
    do:
      Enum.all?(
        paths,
        &(is_binary(&1) and &1 != "" and String.valid?(&1) and
            :binary.match(&1, <<0>>) == :nomatch)
      )

  defp valid_read_paths?(_paths), do: false

  # Scratch is namespace-local tmpfs, never a writable host directory. Bound
  # aggregate cache storage independently of the decoder's per-file limit.
  defp valid_scratch_bytes?(bytes),
    do: is_integer(bytes) and bytes >= 0 and bytes <= 256 * 1024 * 1024

  defp timeout_executable,
    do: System.find_executable("timeout") || System.find_executable("gtimeout")

  defp run_guarded(executable, arguments, options) do
    case timeout_executable() do
      nil ->
        {:error, :timeout_guard_not_found}

      watchdog ->
        timeout = min(positive_option(options, :timeout, @default_timeout), @maximum_timeout)
        maximum = positive_option(options, :max_output_bytes, @default_output_bytes)
        deadline = System.monotonic_time(:millisecond) + timeout

        # Closing a port only closes its pipes; a silent decoder can keep
        # running. GNU timeout owns the process group and its independent
        # timer. Do not use --foreground (it leaves children outside that
        # timeout), or race a numeric PID with a separate kill command.
        duration = :erlang.float_to_binary(timeout / 1_000, decimals: 3) <> "s"

        port =
          Port.open({:spawn_executable, watchdog}, [
            :use_stdio,
            :stream,
            :exit_status,
            :binary,
            :stderr_to_stdout,
            args: ["--signal=KILL", "--", duration, executable | arguments]
          ])

        try do
          case Keyword.fetch(options, :output_device) do
            {:ok, device} -> receive_output_to_device(port, deadline, maximum, device, 0, "")
            :error -> receive_output(port, deadline, maximum, [], 0)
          end
        after
          close_port(port)
        end
    end
  end

  defp valid_arguments?(arguments) do
    Enum.all?(arguments, fn argument ->
      is_binary(argument) and :binary.match(argument, <<0>>) == :nomatch
    end)
  end

  defp positive_option(options, key, default) do
    case Keyword.get(options, key, default) do
      value when is_integer(value) and value > 0 -> value
      _ -> default
    end
  end

  defp receive_output(port, deadline, maximum, chunks, size) do
    remaining = deadline - System.monotonic_time(:millisecond)

    # A receive with `after 0` still consumes already-queued messages. Check the
    # deadline first so a constantly ready mailbox cannot bypass the timeout.
    if remaining <= 0 do
      {:error, :timeout}
    else
      receive do
        {^port, {:data, data}} ->
          output_size = size + byte_size(data)

          if output_size <= maximum do
            receive_output(port, deadline, maximum, [data | chunks], output_size)
          else
            {:error, :output_too_large}
          end

        {^port, {:exit_status, 0}} ->
          {:ok, chunks |> Enum.reverse() |> IO.iodata_to_binary()}

        {^port, {:exit_status, status}} ->
          {:error, status}
      after
        remaining -> {:error, :timeout}
      end
    end
  end

  defp receive_output_to_device(port, deadline, maximum, device, size, diagnostic) do
    remaining = deadline - System.monotonic_time(:millisecond)

    if remaining <= 0 do
      {:error, :timeout}
    else
      receive do
        {^port, {:data, data}} ->
          output_size = size + byte_size(data)

          if output_size <= maximum do
            case :file.write(device, data) do
              :ok ->
                diagnostic = append_diagnostic(diagnostic, data)
                receive_output_to_device(port, deadline, maximum, device, output_size, diagnostic)

              {:error, reason} ->
                {:error, {:output_write_failed, reason}}
            end
          else
            {:error, :output_too_large}
          end

        {^port, {:exit_status, 0}} ->
          {:ok, :streamed}

        {^port, {:exit_status, status}} ->
          {:error, {:command_failed, status, diagnostic}}
      after
        remaining -> {:error, :timeout}
      end
    end
  end

  defp append_diagnostic(diagnostic, data) do
    remaining = 16 * 1024 - byte_size(diagnostic)

    if remaining > 0 do
      take = min(remaining, byte_size(data))
      diagnostic <> binary_part(data, 0, take)
    else
      diagnostic
    end
  end

  defp close_port(port) do
    try do
      Port.close(port)
    catch
      :error, :badarg -> :ok
    end
  end
end

# End of media_command.ex
