# Project: Unfathomably backend
# File: timezone_backend_test.exs
# Purpose: Exercise the supervised timezone backend with local boundary data.
# Responsibilities: Startup selection, coordinate handling and reload safety.
# Does not download data, start production services or change user records.

defmodule Pleroma.TimezoneBackendTest do
  use ExUnit.Case, async: false

  alias TzWorld.Backend.SpatialIndex

  @index_key {SpatialIndex, :index}

  setup do
    previous_directory = Application.fetch_env(:tz_world, :data_dir)
    previous_index = :persistent_term.get(@index_key, nil)
    directory = Path.join(System.tmp_dir!(), "unfathomably-timezones-#{Ecto.UUID.generate()}")
    File.mkdir_p!(directory)

    on_exit(fn ->
      case previous_directory do
        {:ok, value} -> Application.put_env(:tz_world, :data_dir, value)
        :error -> Application.delete_env(:tz_world, :data_dir)
      end

      if previous_index do
        :persistent_term.put(@index_key, previous_index)
      else
        :persistent_term.erase(@index_key)
      end

      File.rm_rf!(directory)
    end)

    Application.put_env(:tz_world, :data_dir, directory)
    write_boundaries(directory)

    # The original application starts DETS. Starting SpatialIndex locally lets
    # its lookup contract run on that baseline too; the supervision assertion
    # below still proves whether the application itself selected the backend.
    if Process.whereis(SpatialIndex) do
      assert {:ok, :loaded} = SpatialIndex.reload_timezone_data()
    else
      start_supervised!(SpatialIndex)
    end

    {:ok, directory: directory}
  end

  test "the application supervises the supported spatial backend" do
    children = Supervisor.which_children(Pleroma.Supervisor)
    assert Enum.any?(children, fn {id, pid, _, _} -> id == SpatialIndex and is_pid(pid) end)
    refute Enum.any?(children, fn {id, _, _, _} -> id == TzWorld.Backend.DetsWithIndexCache end)
  end

  test "default lookups read the installed boundary version without a DETS cache", context do
    assert TzWorld.fetch_backend() == SpatialIndex
    assert TzWorld.version() == {:ok, "test-boundaries"}
    refute File.exists?(Path.join(context.directory, "timezones-geodata.dets"))
  end

  test "longitude precedes latitude for tuples and Geo points" do
    assert TzWorld.timezone_at({-79.4, 43.7}) == {:ok, "America/Toronto"}
    assert TzWorld.timezone_at(%Geo.Point{coordinates: {2.3, 48.8}}) == {:ok, "Europe/Paris"}

    assert TzWorld.timezone_at(%Geo.PointZ{coordinates: {2.3, 48.8, 100}}) ==
             {:ok, "Europe/Paris"}
  end

  test "concurrent lookups use the same loaded index" do
    results =
      1..32
      |> Task.async_stream(fn _ -> TzWorld.timezone_at({-79.4, 43.7}) end)
      |> Enum.to_list()

    assert Enum.all?(results, &(&1 == {:ok, {:ok, "America/Toronto"}}))
  end

  test "invalid coordinates are rejected before querying the index" do
    for point <- [{181, 0}, {0, 91}, {"2.3", 48.8}, nil] do
      assert TzWorld.timezone_at(point) == {:error, :invalid_point}
    end
  end

  test "an uncovered point is not assigned an invented timezone" do
    assert TzWorld.timezone_at({0, 0}) == {:error, :time_zone_not_found}
    assert TzWorld.all_timezones_at({0, 0}) == {:ok, []}
  end

  test "a failed reload preserves the previously loaded boundaries", context do
    Application.put_env(:tz_world, :data_dir, Path.join(context.directory, "missing"))

    assert TzWorld.reload_timezone_data() == {:error, [{SpatialIndex, {:error, :enoent}}]}
    assert TzWorld.timezone_at({-79.4, 43.7}) == {:ok, "America/Toronto"}
    assert TzWorld.version() == {:ok, "test-boundaries"}
  end

  defp write_boundaries(directory) do
    shapes = [
      rectangle("America/Toronto", -80, -79, 43, 44),
      rectangle("Europe/Paris", 2, 3, 48, 49)
    ]

    # TZW1 is a gzip stream: magic, a 16-bit version length and version,
    # followed by 32-bit-length-prefixed Erlang shape records. The tiny local
    # rectangles keep tests deterministic and independent of internet access.
    version = "test-boundaries"

    records =
      Enum.map(shapes, fn shape ->
        record = :erlang.term_to_binary(shape)
        <<byte_size(record)::32, record::binary>>
      end)

    data = IO.iodata_to_binary(["TZW1", <<byte_size(version)::16>>, version, records])
    File.write!(Path.join(directory, "timezones-geodata.tzw1"), :zlib.gzip(data))
  end

  defp rectangle(timezone, west, east, south, north) do
    boundary = [{west, north}, {west, south}, {east, south}, {east, north}, {west, north}]
    box = %Geo.Polygon{coordinates: [boundary]}
    %Geo.Polygon{coordinates: [boundary], properties: %{tzid: timezone, bounding_box: box}}
  end
end

# end of timezone_backend_test.exs
