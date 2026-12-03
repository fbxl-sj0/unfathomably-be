# Project: Unfathomably private qualification
# File: qualification_formatter.ex
# Purpose: Preserve complete case outcomes and bounded failure diagnostics.
# Responsibilities: Exact inventory, atomic reports and argument-free stack frames.
# This file does not run tests, change logging levels or grant release readiness.

defmodule Pleroma.QualificationFormatter do
  @moduledoc false
  use GenServer

  # Assertion messages may contain large fixtures. Keep failure evidence useful
  # without copying entire payloads or stack-frame argument values into JSON.
  @message_limit 4_096
  @frame_limit 12

  @impl true
  def init(_options), do: {:ok, %{cases: []}}

  def case_result(test) do
    status =
      case test.state do
        nil -> "passed"
        {:excluded, _} -> "excluded"
        {:skipped, _} -> "skipped"
        _ -> "failed"
      end

    %{
      id: "#{test.module}:#{test.name}",
      status: status,
      microseconds: test.time,
      failures: failures(test.state)
    }
  end

  @impl true
  def handle_cast({:test_finished, test}, state) do
    {:noreply, %{state | cases: [case_result(test) | state.cases]}}
  end

  def handle_cast({:suite_finished, duration}, state) do
    configuration = Application.fetch_env!(:pleroma, :qualification_report)

    selected =
      configuration.inventory |> Enum.filter(& &1.selected) |> Enum.map(& &1.id) |> MapSet.new()

    cases = state.cases |> Enum.filter(&MapSet.member?(selected, &1.id)) |> Enum.sort_by(& &1.id)

    result = %{
      schema: 1,
      suite: "exunit",
      scope: configuration.scope,
      inventory: configuration.inventory,
      cases: cases,
      duration: duration,
      sourceDigest: configuration.source_digest,
      runtime: %{elixir: System.version(), otp: System.otp_release()}
    }

    temporary = configuration.path <> ".tmp"
    if File.exists?(configuration.path), do: raise("qualification report cannot be overwritten")
    File.write!(temporary, Jason.encode!(result, pretty: true), [:exclusive])
    File.rename!(temporary, configuration.path)
    {:noreply, state}
  end

  def handle_cast(_event, state), do: {:noreply, state}

  defp failures({:failed, items}) when is_list(items), do: Enum.map(items, &failure/1)
  defp failures(nil), do: []
  defp failures({:excluded, _}), do: []
  defp failures({:skipped, _}), do: []
  defp failures(other), do: [failure({:unknown, other, []})]

  defp failure({kind, reason, stacktrace}) when is_atom(kind) and is_list(stacktrace) do
    exception? = is_exception(reason)
    message = if exception?, do: Exception.message(reason), else: inspect(reason, limit: 8)

    %{
      kind: Atom.to_string(kind),
      exception: if(exception?, do: Atom.to_string(reason.__struct__), else: nil),
      message: String.slice(message, 0, @message_limit),
      truncated: String.length(message) > @message_limit,
      frames: stacktrace |> Enum.take(@frame_limit) |> Enum.map(&frame/1)
    }
  end

  defp failure(other), do: failure({:unknown, other, []})

  defp frame({module, function, arguments, location}) when is_list(location) do
    %{
      module: to_string(module),
      function: to_string(function),
      arity: if(is_list(arguments), do: length(arguments), else: arguments),
      file: if(location[:file], do: to_string(location[:file]), else: nil),
      line: location[:line]
    }
  end

  defp frame(_other), do: %{unavailable: true}
end

# end of qualification_formatter.ex
