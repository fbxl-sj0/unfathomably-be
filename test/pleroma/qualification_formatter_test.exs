# Project: Unfathomably private qualification
# File: qualification_formatter_test.exs
# Purpose: Keep failed qualification cases visible in bounded machine evidence.
# Responsibilities: Outcome fidelity, message limits and stack argument privacy.
# This file does not run production commands or claim passing release gates.

defmodule Pleroma.QualificationFormatterTest do
  use ExUnit.Case, async: true

  alias Pleroma.QualificationFormatter

  test "a passing case keeps its identity timing and empty failure list" do
    result = QualificationFormatter.case_result(case_data(nil))
    assert result.status == "passed"
    assert result.id == "Elixir.Pleroma.QualificationFormatterTest:test fixture"
    assert result.microseconds == 123
    assert result.failures == []
  end

  test "failed assertions retain their reason without stack argument values" do
    state =
      {:failed,
       [
         {:error, %RuntimeError{message: "private fixture failure"},
          [
            {__MODULE__, :fixture, ["argument_must_not_be_copied"],
             [file: ~c"fixture.ex", line: 9]}
          ]}
       ]}

    result = QualificationFormatter.case_result(case_data(state))
    assert result.status == "failed"
    assert [failure] = result.failures
    assert failure.exception == "Elixir.RuntimeError"
    assert failure.message == "private fixture failure"
    assert [%{arity: 1, file: "fixture.ex", line: 9}] = failure.frames
    refute Jason.encode!(result) =~ "argument_must_not_be_copied"
  end

  test "oversized assertion messages are bounded and explicitly marked" do
    state = {:failed, [{:error, %RuntimeError{message: String.duplicate("x", 10_000)}, []}]}
    result = QualificationFormatter.case_result(case_data(state))
    assert result.status == "failed"
    assert [failure] = result.failures
    assert String.length(failure.message) == 4_096
    assert failure.truncated
  end

  test "exclusions and skips cannot become passing cases" do
    for {state, status} <- [{:excluded, "excluded"}, {:skipped, "skipped"}] do
      result = QualificationFormatter.case_result(case_data({state, :fixture}))
      assert result.status == status
      assert result.failures == []
    end
  end

  test "an unexpected case state remains a failed case with diagnostics" do
    result = QualificationFormatter.case_result(case_data(:unexpected_state))
    assert result.status == "failed"
    assert [%{kind: "unknown", message: ":unexpected_state"}] = result.failures
  end

  test "exit failures retain their class and bounded stack frames" do
    stacktrace = for _ <- 1..20, do: {__MODULE__, :fixture, 0, [line: 7]}

    result =
      QualificationFormatter.case_result(case_data({:failed, [{:exit, :shutdown, stacktrace}]}))

    assert result.status == "failed"
    assert [%{kind: "exit", message: ":shutdown", exception: nil} = failure] = result.failures
    assert length(failure.frames) == 12
  end

  defp case_data(state), do: %{module: __MODULE__, name: "test fixture", time: 123, state: state}
end

# end of qualification_formatter_test.exs
