# Project: Unfathomably remote media qualification
# File: remote_media_fixture.ex
# Purpose: Exercise real preview bytes and caches with a counted HTTP boundary.
# Responsibilities: Small WebP inputs, owned roots and visible request attempts.
# Does not contact public peers, bypass request policy or mock preview bodies.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.RemoteMediaFixture do
  @moduledoc false

  alias Pleroma.Helpers.MediaCommand
  alias Pleroma.UploadStorageFixture
  alias Pleroma.Web.MediaProxy

  # Keep diagnostic storage bounded even when a broken consumer loops.
  @max_recorded_requests 32

  def new do
    storage = UploadStorageFixture.new()
    file = Path.join(storage.root, "origin.webp")
    executable = System.find_executable("convert") || raise "WebP fixture encoder is unavailable"

    # A real, tiny WebP tests the decoder path; a JPEG with a WebP HTTP label
    # would conceal format-specific cache or conversion defects.
    {:ok, _output} =
      MediaCommand.run(executable, [storage.source, "-resize", "16x16>", "webp:" <> file],
        timeout: 2_000,
        max_output_bytes: 1_024
      )

    bytes = File.read!(file)
    <<"RIFF", _size::little-32, "WEBP", _rest::binary>> = bytes
    origin = "https://images.example/native-preview-#{Ecto.UUID.generate()}.webp"
    proxy = MediaProxy.encode_url(origin)
    preview = MediaProxy.encode_preview_url(origin)
    {:ok, log} = Agent.start_link(fn -> %{count: 0, entries: []} end)

    ExUnit.Callbacks.on_exit(fn ->
      if Process.alive?(log), do: Agent.stop(log)

      for static <- [false, true], do: Cachex.del(:media_preview_cache, {proxy, static})
      Cachex.del(:failed_media_helper_cache, proxy)
      Cachex.del(MediaProxy.cache_table(), proxy)
      Cachex.del(MediaProxy.cache_table(), preview)
    end)

    %{storage: storage, bytes: bytes, origin: origin, proxy: proxy, preview: preview, log: log}
  end

  def install(context), do: install(context, &respond(context, &1))

  def install(context, handler) do
    Tesla.Mock.mock(fn request ->
      method = request.method |> to_string() |> String.upcase()

      count =
        Agent.get_and_update(context.log, fn state ->
          entry = {method, request.url}

          next = %{
            count: state.count + 1,
            entries: Enum.take([entry | state.entries], @max_recorded_requests)
          }

          {next.count, next}
        end)

      if count > @max_recorded_requests, do: raise("Remote media fixture request budget exceeded")
      handler.(request)
    end)
  end

  def respond(context, request) do
    method = request.method |> to_string() |> String.upcase()

    case {method, request.url} do
      {"HEAD", url} when url == context.proxy ->
        %Tesla.Env{status: 200, body: "", headers: headers(context)}

      {"GET", url} when url == context.proxy ->
        %Tesla.Env{status: 200, body: context.bytes, headers: headers(context)}

      _other ->
        # Every attempt is recorded before returning an ordinary HTTP failure.
        # A rescued unexpected mock exception must not simulate good policy.
        %Tesla.Env{status: 599, body: "", headers: []}
    end
  end

  def requests(context), do: Agent.get(context.log, &Enum.reverse(&1.entries))
  def request_count(context), do: Agent.get(context.log, & &1.count)

  def input_files do
    System.tmp_dir!()
    |> File.ls!()
    |> Enum.filter(&String.starts_with?(&1, "pleroma-media-preview-input-"))
    |> Enum.sort()
  end

  defp headers(context) do
    [{"content-type", "image/webp"}, {"content-length", to_string(byte_size(context.bytes))}]
  end
end

# end of remote_media_fixture.ex
