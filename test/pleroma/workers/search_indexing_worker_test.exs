# Unfathomably search queue
# File: search_indexing_worker_test.exs
# Purpose: Prove indexing lookup failures retain work instead of becoming absence.
# Responsibilities: Dispatch, backend autoload and real Oban retry transitions.
# Does not contact production search services or create federated activities.

defmodule Pleroma.Workers.SearchIndexingWorkerTest do
  use Pleroma.DataCase

  import Mock
  import Mox, only: [stub: 3]

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Search
  alias Pleroma.Search.DatabaseSearch
  alias Pleroma.Search.Meilisearch
  alias Pleroma.UnstubbedConfigMock, as: ConfigMock
  alias Pleroma.Workers.SearchIndexingWorker, as: Worker

  setup do
    clear_config([Search, :module], DatabaseSearch)

    stub(ConfigMock, :get, fn [Search, :module], nil ->
      Pleroma.Config.get([Search, :module])
    end)

    :ok
  end

  test "transient activity lookup failures are not canceled as missing activities" do
    with_mock Activity, [:passthrough],
      get_by_id_with_object: fn _id ->
        raise DBConnection.ConnectionError, message: "temporary"
      end do
      assert_raise DBConnection.ConnectionError, fn ->
        Worker.perform(%Oban.Job{args: %{"op" => "add_to_index", "activity" => "existing"}})
      end
    end
  end

  test "transient object lookup failures cannot delete external documents" do
    clear_config([Search, :module], Meilisearch)
    owner = self()

    with_mocks [
      {Object, [:passthrough],
       [get_by_id: fn _id -> raise DBConnection.ConnectionError, message: "temporary" end]},
      {Meilisearch, [:passthrough],
       [
         remove_from_index_id: fn id ->
           send(owner, {:deleted, id})
           :ok
         end
       ]}
    ] do
      assert_raise DBConnection.ConnectionError, fn ->
        Worker.perform(%Oban.Job{args: %{"op" => "remove_from_index", "object" => 42}})
      end

      refute_received {:deleted, _id}
    end
  end

  test "Oban keeps a transient lookup failure retryable in the real job table" do
    Oban.Testing.with_testing_mode(:manual, fn ->
      with_mock Activity, [:passthrough],
        get_by_id_with_object: fn _id ->
          raise DBConnection.ConnectionError, message: "temporary"
        end do
        assert {:ok, job} =
                 Oban.insert(
                   Worker.new(%{"op" => "add_to_index", "activity" => "existing"},
                     queue: "search_lookup_contract",
                     max_attempts: 3
                   )
                 )

        assert %{failure: 1, success: 0} =
                 Oban.drain_queue(queue: "search_lookup_contract", with_limit: 1)

        persisted = Repo.get!(Oban.Job, job.id)
        assert persisted.state == "retryable"
        assert persisted.attempt == 1
        assert persisted.cancelled_at == nil
        assert [_error] = persisted.errors
      end
    end)
  end

  test "a genuinely missing activity remains a terminal cancellation" do
    with_mock Activity, [:passthrough], get_by_id_with_object: fn _id -> nil end do
      assert {:cancel, :activity_not_found} =
               Worker.perform(%Oban.Job{args: %{"op" => "add_to_index", "activity" => "missing"}})
    end
  end

  test "malformed activity identifiers remain terminal without hiding other errors" do
    with_mock Activity, [:passthrough],
      get_by_id_with_object: fn _id -> raise Ecto.CastError, type: :integer, value: "bad" end do
      assert {:cancel, :invalid_activity_id} =
               Worker.perform(%Oban.Job{args: %{"op" => "add_to_index", "activity" => "bad"}})
    end
  end

  test "malformed object identifiers do not request deletion from the backend" do
    clear_config([Search, :module], Meilisearch)
    owner = self()

    with_mocks [
      {Object, [:passthrough],
       [get_by_id: fn _id -> raise Ecto.CastError, type: :integer, value: "bad" end]},
      {Meilisearch, [:passthrough],
       [
         remove_from_index_id: fn id ->
           send(owner, {:deleted, id})
           :ok
         end
       ]}
    ] do
      assert {:cancel, :invalid_object_id} =
               Worker.perform(%Oban.Job{
                 args: %{"op" => "remove_from_index", "object" => "bad/id"}
               })

      refute_received {:deleted, _id}
    end
  end

  test "backends without document-ID deletion retain the compatibility cancellation" do
    with_mock Object, [:passthrough], get_by_id: fn _id -> nil end do
      assert {:cancel, :object_not_found} =
               Worker.perform(%Oban.Job{args: %{"op" => "remove_from_index", "object" => 42}})
    end
  end

  test "legacy external keys remain removable when they cannot cast to SQL IDs" do
    clear_config([Search, :module], Meilisearch)
    owner = self()

    with_mocks [
      {Object, [:passthrough],
       [get_by_id: fn _id -> raise Ecto.CastError, type: :integer, value: "B9legacy" end]},
      {Meilisearch, [:passthrough],
       [
         remove_from_index_id: fn id ->
           send(owner, {:deleted, id})
           :ok
         end
       ]}
    ] do
      assert :ok =
               Worker.perform(%Oban.Job{
                 args: %{"op" => "remove_from_index", "object" => "B9legacy"}
               })

      assert_received {:deleted, "B9legacy"}
    end
  end

  test "an unavailable configured backend is an error rather than a missing-object success" do
    clear_config([Search, :module], __MODULE__.UnavailableBackend)

    with_mock Object, [:passthrough], get_by_id: fn _id -> nil end do
      assert {:error, {:search_backend_unavailable, :nofile}} =
               Worker.perform(%Oban.Job{args: %{"op" => "remove_from_index", "object" => 42}})
    end
  end

  test "a supported backend is autoloaded before deleting a pruned object's document" do
    module = __MODULE__.LazyBackend

    directory =
      Path.join(
        System.tmp_dir!(),
        "unfathomably-search-autoload-#{System.unique_integer([:positive])}"
      )

    File.mkdir!(directory)

    [{^module, beam}] =
      Code.compile_string("""
      defmodule #{inspect(module)} do
        def remove_from_index_id(id) do
          send(self(), {:removed_pruned_document, id})
          :ok
        end
      end
      """)

    beam_path = Path.join(directory, "#{module}.beam")
    File.write!(beam_path, beam)
    :code.delete(module)
    :code.purge(module)
    Code.prepend_path(directory)

    on_exit(fn ->
      :code.delete(module)
      :code.purge(module)
      Code.delete_path(directory)
      File.rm!(beam_path)
      File.rmdir!(directory)
    end)

    refute :code.is_loaded(module)
    clear_config([Search, :module], module)

    with_mock Object, [:passthrough], get_by_id: fn _id -> nil end do
      assert :ok = Worker.perform(%Oban.Job{args: %{"op" => "remove_from_index", "object" => 42}})
      assert_received {:removed_pruned_document, 42}
    end
  end

  test "valid activity dispatch still succeeds with the native database backend" do
    with_mock Activity, [:passthrough],
      get_by_id_with_object: fn _id -> %Activity{id: "existing"} end do
      assert :ok =
               Worker.perform(%Oban.Job{
                 args: %{"op" => "add_to_index", "activity" => "existing"}
               })
    end
  end

  test "unsupported operations and empty identifiers remain discarded" do
    assert :discard = Worker.perform(%Oban.Job{args: %{"op" => "unknown"}})
    assert :discard = Worker.perform(%Oban.Job{args: %{"op" => "add_to_index", "activity" => ""}})
  end
end

# end of search_indexing_worker_test.exs
