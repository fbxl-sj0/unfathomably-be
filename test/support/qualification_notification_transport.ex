# Project: Unfathomably private notification transport qualification
# File: qualification_notification_transport.ex
# Purpose: Consume clustered notification messages through the native handler.
# Responsibilities: Real OAuth authentication, bounded pause and observed outcomes.
# Does not emulate notification rendering or claim a TCP/WebSocket handshake test.

defmodule Pleroma.QualificationNotificationTransport do
  use GenServer

  alias Pleroma.QualificationSafety
  alias Pleroma.Web.MastodonAPI.WebsocketHandler

  def start(token), do: GenServer.start(__MODULE__, token)
  def pause(pid), do: GenServer.call(pid, :pause)
  def resume(pid), do: GenServer.call(pid, :resume)
  def snapshot(pid), do: GenServer.call(pid, :snapshot)

  @impl true
  def init(token) do
    QualificationSafety.assert_private!()

    {:ok, transport} =
      WebsocketHandler.connect(%{
        params: %{"stream" => "user:notification", "access_token" => token.token}
      })

    {:ok, transport} = WebsocketHandler.init(transport)

    {:ok,
     %{transport: transport, paused: false, queued: [], frames: [], received: 0, consumed: 0}}
  end

  @impl true
  def handle_call(:pause, _from, state), do: {:reply, :ok, %{state | paused: true}}

  def handle_call(:snapshot, _from, state),
    do: {:reply, Map.take(state, [:frames, :received, :consumed]), state}

  def handle_call(:resume, _from, state) do
    next =
      Enum.reduce(Enum.reverse(state.queued), %{state | queued: [], paused: false}, &consume/2)

    {:reply, :ok, next}
  end

  @impl true
  def handle_info({:render_with_user, _, _, _, _} = message, state) do
    state = %{state | received: state.received + 1}

    cond do
      state.paused and length(state.queued) >= 128 ->
        {:stop, :qualification_notification_overflow, state}

      state.paused ->
        {:noreply, %{state | queued: [message | state.queued]}}

      true ->
        {:noreply, consume(message, state)}
    end
  end

  def handle_info(message, state), do: {:noreply, consume(message, state)}

  defp consume(message, state) do
    case WebsocketHandler.handle_info(message, state.transport) do
      {:ok, transport} ->
        %{state | transport: transport, consumed: state.consumed + 1}

      {:push, {:text, frame}, transport} ->
        if length(state.frames) >= 128, do: raise("qualification notification frame overflow")

        %{
          state
          | transport: transport,
            frames: [frame | state.frames],
            consumed: state.consumed + 1
        }

      {:push, {:ping, _}, transport} ->
        %{state | transport: transport}

      {:stop, reason, _transport} ->
        raise "qualification transport stopped: #{inspect(reason)}"
    end
  end

  @impl true
  def terminate(reason, state), do: WebsocketHandler.terminate(reason, state.transport)
end

# end of qualification_notification_transport.ex
