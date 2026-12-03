# Project: Unfathomably transport qualification
# File: cowboy_backpressure_test.exs
# Purpose: Preserve the upstream HTTP/1 socket-backpressure correction.
# Responsibilities: Exercise parsing and passive notifications with mocks.
# This file does not open network connections or generate exhaustion traffic.

defmodule Pleroma.Security.CowboyBackpressureTest do
  use ExUnit.Case, async: false

  @source Path.expand("../../../vendor/cowboy/src/cowboy_http.erl", __DIR__)
  @fixed_sha256 "196de85286aac4646615aebd49e1b96e5c99a33f55448afac3586cac0843e851"
  @fixture :unfathomably_cowboy_http_backpressure_test

  defmodule Transport do
    def messages, do: {:fixture_data, :fixture_closed, :fixture_error, :fixture_passive}

    def setopts(_socket, options) do
      send(self(), {:transport_options, options})
      :ok
    end
  end

  setup_all do
    assert {:ok, original} =
             :epp.parse_file(
               String.to_charlist(@source),
               [String.to_charlist(Path.dirname(@source))],
               []
             )

    # Keep the actual parser, passive helper and receive clauses. Returning
    # before the next receive lets the tests inspect state without a socket.
    forms =
      Enum.flat_map(original, fn
        {:attribute, line, :module, _name} ->
          [{:attribute, line, :module, @fixture}]

        {:function, _line, :before_loop, 1, _clauses} ->
          [parse_form("before_loop(State) -> State.")]

        {:eof, _line} ->
          []

        form ->
          [form]
      end)

    state =
      parse_form("""
      fixture_state(Active) ->
        #state{parent=self(), socket=self(), transport='#{Transport}',
               active=Active, in_state=ps_next_request, stream=#stream{id=1},
               opts=\#{active_n => 1}}.
      """)

    inspect_state =
      parse_form("fixture_result(State) -> {State#state.active, State#state.buffer}.")

    assert {:ok, @fixture, beam, _warnings} =
             :compile.forms(forms ++ [state, inspect_state], [
               :binary,
               :return_errors,
               :return_warnings,
               :export_all,
               :nowarn_export_all
             ])

    assert {:module, @fixture} = :code.load_binary(@fixture, ~c"cowboy_backpressure_test", beam)

    on_exit(fn ->
      :code.delete(@fixture)
      :code.purge(@fixture)
    end)

    :ok
  end

  test "the vendored HTTP module matches the fixed upstream source" do
    assert Base.encode16(:crypto.hash(:sha256, File.read!(@source)), case: :lower) ==
             @fixed_sha256
  end

  test "pending pipelined bytes put the transport in passive mode" do
    state = apply(@fixture, :fixture_state, [true])
    result = apply(@fixture, :parse, ["next", state])

    assert apply(@fixture, :fixture_result, [result]) == {false, "next"}
    assert_received {:transport_options, [active: false]}
  end

  test "an empty buffer keeps close notifications active" do
    state = apply(@fixture, :fixture_state, [true])
    result = apply(@fixture, :parse, ["", state])

    assert apply(@fixture, :fixture_result, [result]) == {true, ""}
    refute_received {:transport_options, _}
  end

  test "a stale passive notification cannot reactivate a paused transport" do
    state = apply(@fixture, :fixture_state, [false])
    send(self(), {:fixture_passive, self()})
    result = apply(@fixture, :loop, [state])

    assert apply(@fixture, :fixture_result, [result]) == {false, ""}
    refute_received {:transport_options, _}
  end

  test "an active transport still handles ordinary passive notifications" do
    state = apply(@fixture, :fixture_state, [true])
    send(self(), {:fixture_passive, self()})
    result = apply(@fixture, :loop, [state])

    assert apply(@fixture, :fixture_result, [result]) == {true, ""}
    assert_received {:transport_options, [active: 1]}
  end

  defp parse_form(source) do
    {:ok, tokens, _line} = :erl_scan.string(String.to_charlist(source))
    {:ok, form} = :erl_parse.parse_form(tokens)
    form
  end
end

# end of cowboy_backpressure_test.exs
