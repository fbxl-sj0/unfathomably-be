# Unfathomably BE
# File: decoded_storage_boundary_test.exs
# Purpose: Prove federated text, JSONB, identity and actual SQL boundaries.
# Responsibilities: Preserve legitimate remote data; reject unsafe stored
# values before SQL; distinguish terminal validation from retryable transport.
# Does not contact peers, rewrite authenticated documents, or publish live content.

defmodule Pleroma.Web.ActivityPub.DecodedStorageBoundaryTest do
  use Pleroma.DataCase, async: false

  import ExUnit.CaptureLog
  import Mock

  alias Pleroma.Activity
  alias Pleroma.ATProto.BridgyCompat
  alias Pleroma.Hashtag
  alias Pleroma.Nostr.MostrCompat
  alias Pleroma.Object
  alias Pleroma.Object.Fetcher
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.IndexedId
  alias Pleroma.Web.ActivityPub.JSONSafety
  alias Pleroma.Web.Federator
  alias Pleroma.Workers.ReceiverWorker
  alias Pleroma.Workers.RemoteFetcherWorker

  @actor "https://remote.example/actor"

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :federating], true)
    :ok
  end

  test "rejects NUL in nested decoded JSON values" do
    refute JSONSafety.storable?(%{"attachment" => [%{"name" => "bad" <> <<0>>}]})
  end

  test "rejects NUL in decoded JSON keys" do
    refute JSONSafety.storable?(%{("bad" <> <<0>>) => "value"})
  end

  test "rejects invalid UTF-8 in nested values" do
    refute JSONSafety.storable?(%{"attachment" => [%{"name" => <<255>>}]})
  end

  test "rejects invalid UTF-8 in decoded keys" do
    refute JSONSafety.storable?(%{<<255>> => "value"})
  end

  test "checks atom key names without creating atoms from remote strings" do
    refute JSONSafety.storable?(%{:"bad\0key" => "value"})
    assert JSONSafety.storable?(%{name: "A name", enabled: true, deleted: nil})
  end

  test "preserves valid international text and JSON primitives" do
    assert JSONSafety.storable?(%{
             "name" => "Caf\u00e9 \u65e5\u672c\u8a9e",
             "data" => [nil, true, false, 123, 1.5]
           })

    refute JSONSafety.text?(nil)
    refute JSONSafety.text?(123)
  end

  test "storage checks do not rewrite document bytes or identifiers" do
    data = %{"id" => "https://Remote.example/%41?key=%2F", "content" => " e\u0301 "}
    wire = Jason.encode!(data)
    digest = :crypto.hash(:sha256, wire)
    assert JSONSafety.storable?(data)
    assert Jason.encode!(data) == wire
    assert :crypto.hash(:sha256, Jason.encode!(data)) == digest
    assert data["id"] == "https://Remote.example/%41?key=%2F"
  end

  test "Jason permits JSON NUL but the storage boundary rejects it" do
    assert {:ok, data} = Jason.decode(~S({"content":"\u0000"}))
    refute JSONSafety.storable?(data)
  end

  test "valid UTF-16 surrogate pairs decode to storable UTF-8" do
    assert {:ok, data} = Jason.decode(~S({"content":"\ud83d\ude00"}))
    assert JSONSafety.storable?(data)
  end

  test "Jason rejects lone UTF-16 surrogates before storage" do
    for wire <- [~S({"content":"\ud800"}), ~S({"content":"\udc00"}), ~S({"content":"\ud800x"})] do
      assert {:error, %Jason.DecodeError{}} = Jason.decode(wire)
    end
  end

  test "Jason rejects invalid UTF-8 on the JSON wire" do
    assert {:error, %Jason.DecodeError{}} = Jason.decode(<<"{\"content\":\"", 255, "\"}">>)
  end

  test "Jason rejects non-finite JSON numbers" do
    for number <- ["NaN", "Infinity", "-Infinity"] do
      assert {:error, %Jason.DecodeError{}} = Jason.decode("{\"number\":" <> number <> "}")
    end
  end

  test "Jason rejects overflowing JSON exponents" do
    assert {:error, %Jason.DecodeError{}} = Jason.decode(~S({"number":1e9999}))
  end

  test "NUL keys are rejected rather than cleaned into another key" do
    assert {:ok, data} = Jason.decode(~S({"title":"first","title\u0000":"second"}))
    assert map_size(data) == 2
    refute JSONSafety.storable?(data)
    assert data["title"] == "first"
  end

  test "accepts indexed identifiers at the ASCII byte ceiling" do
    assert IndexedId.valid?(reference(2_048))
    refute IndexedId.valid?(reference(2_049))
  end

  test "counts multibyte identifiers in bytes not characters" do
    assert IndexedId.valid?(String.duplicate("\u00e9", 1_024))
    refute IndexedId.valid?(String.duplicate("\u00e9", 1_025))
  end

  test "combining graphemes cannot bypass the index budget" do
    value = String.duplicate("e\u0301", 683)
    assert String.length(value) == 683
    assert byte_size(value) == 2_049
    refute IndexedId.valid?(value)
  end

  test "NUL identifiers are invalid even within the byte budget" do
    refute IndexedId.valid?(@actor <> <<0>>)
  end

  test "invalid UTF-8 identifiers are rejected within the byte budget" do
    refute IndexedId.valid?(<<255>>)
  end

  test "legacy idless envelopes retain changeset compatibility" do
    assert IndexedId.validate_data(:data, %{}) == []
    assert IndexedId.validate_data(:data, %{"id" => nil}) == []
  end

  test "non-string and atom-keyed overlong identifiers cannot bypass validation" do
    assert [_error] = IndexedId.validate_data(:data, %{"id" => %{}})
    assert [_error] = IndexedId.validate_data(:data, %{"id" => ["not-an-id"]})
    assert [_error] = IndexedId.validate_data(:data, %{id: reference(2_049)})
  end

  test "conflicting string and atom keys cannot bypass indexed reference checks" do
    assert [_error] = IndexedId.validate_data(:data, %{"id" => nil, id: reference(2_049)})

    assert [_error] =
             IndexedId.validate_data(:data, %{"actor" => @actor, actor: reference(2_049)})

    assert [_error] =
             IndexedId.validate_data(
               :data,
               %{"object" => %{}, object: %{"inReplyTo" => reference(2_049)}}
             )
  end

  test "indexed actor and reply references are bounded by UTF-8 bytes" do
    valid_reference = reference(2_048)
    overlong_reference = reference(2_049)

    assert IndexedId.validate_data(:data, %{"actor" => valid_reference}) == []
    assert [_error] = IndexedId.validate_data(:data, %{"actor" => overlong_reference})

    assert [_error] =
             IndexedId.validate_data(:data, %{"attributedTo" => overlong_reference}, :object)

    assert [_error] =
             IndexedId.validate_data(:data, %{"inReplyTo" => overlong_reference}, :object)

    assert [_error] =
             IndexedId.validate_data(
               :data,
               %{"object" => %{"inReplyTo" => overlong_reference}},
               :activity
             )
  end

  test "indexed references preserve ActivityStreams arrays and embedded objects" do
    actor_object = %{"id" => @actor, "type" => "Person"}
    actor_link = %{"type" => "Link", "href" => @actor}

    assert IndexedId.validate_data(:data, %{"actor" => [@actor, actor_object]}) == []
    assert IndexedId.validate_data(:data, %{"actor" => actor_object}) == []

    assert IndexedId.validate_data(
             :data,
             %{"attributedTo" => [@actor, actor_object]},
             :object
           ) == []

    assert IndexedId.validate_data(:data, %{"inReplyTo" => actor_link}, :object) == []
    assert IndexedId.validate_data(:data, %{"inReplyTo" => []}, :object) == []
  end

  test "structured indexed references still obey the complete index byte budget" do
    assert [_error] =
             IndexedId.validate_data(
               :data,
               %{"actor" => [reference(1_024), reference(1_024)]}
             )

    oversized_actor = %{"id" => @actor, "summary" => String.duplicate("x", 2_048)}
    assert [_error] = IndexedId.validate_data(:data, %{"actor" => oversized_actor})
  end

  test "stores an exact valid object and its maximum-length identifier" do
    data = note(reference(2_048)) |> Map.put("content", "Caf\u00e9 e\u0301")
    assert {:ok, object} = Object.create(data)
    assert object.data == data
    assert Object.get_by_ap_id(data["id"]).data == data
  end

  test "rejects overlong object IDs without partial rows or tags" do
    assert_object_rejected(note(reference(2_049)))
  end

  test "rejects overlong indexed object references without partial rows" do
    for field <- ["actor", "attributedTo", "inReplyTo"] do
      assert_object_rejected(Map.put(note(), field, reference(2_049)))
    end
  end

  test "rejects NUL object IDs before the advisory lock binds text" do
    assert_object_rejected(note(@actor <> <<0>>))
    assert Repo.query!("SELECT 1").rows == [[1]]
  end

  test "rejects invalid UTF-8 object IDs before the advisory lock" do
    assert_object_rejected(note(<<255>>))
    assert Repo.query!("SELECT 1").rows == [[1]]
  end

  test "rejects nested NUL object metadata before hashtag insertion" do
    data =
      note()
      |> Map.put("attachment", [%{"name" => "bad" <> <<0>>}])
      |> Map.put("tag", ["no-orphan"])

    assert_object_rejected(data)
  end

  test "rejects NUL object keys before JSONB storage" do
    assert_object_rejected(Map.put(note(), "bad" <> <<0>>, "value"))
  end

  test "rejects invalid UTF-8 object text before JSONB storage" do
    assert_object_rejected(Map.put(note(), "content", <<255>>))
  end

  test "direct object changesets enforce the index budget" do
    changeset = Object.change(%Object{}, %{data: note(reference(2_049))})
    refute changeset.valid?
    assert {:error, %Ecto.Changeset{}} = Repo.insert(changeset)
  end

  test "rejected object edits leave the stored document unchanged" do
    assert {:ok, object} = Object.create(note())
    data = Map.put(object.data, "content", <<255>>)
    assert {:error, %Ecto.Changeset{}} = object |> Object.change(%{data: data}) |> Repo.update()
    assert Repo.get!(Object, object.id).data == object.data
  end

  test "duplicate object IDs do not bypass metadata safety" do
    assert {:ok, object} = Object.create(note())
    assert_object_rejected(Map.put(object.data, "content", "bad" <> <<0>>))
    assert Repo.get!(Object, object.id).data == object.data
  end

  test "idless objects still use their ordinary storage transaction" do
    data = note() |> Map.delete("id")
    assert {:ok, object} = Object.create(data)
    assert object.data == data
  end

  test "stores exact valid activity text at the index byte ceiling" do
    data = activity_data(reference(2_048))
    assert {:ok, activity} = insert_activity(data)
    assert activity.data == data
  end

  test "rejects overlong activity identifiers as changeset errors" do
    assert {:error, %Ecto.Changeset{}} = insert_activity(activity_data(reference(2_049)))
  end

  test "rejects overlong activity actor and nested reply references as changeset errors" do
    actor_data = Map.put(activity_data(), "actor", reference(2_049))

    reply_data =
      activity_data()
      |> Map.put("object", %{
        "id" => @actor <> "/object",
        "inReplyTo" => reference(2_049)
      })

    assert {:error, %Ecto.Changeset{}} = insert_activity(actor_data)
    assert {:error, %Ecto.Changeset{}} = insert_activity(reply_data)
  end

  test "rejects unsafe activity identifiers without a SQL exception" do
    for id <- [@actor <> <<0>>, <<255>>] do
      assert {:error, %Ecto.Changeset{}} = insert_activity(activity_data(id))
    end

    assert Repo.query!("SELECT 1").rows == [[1]]
  end

  test "rejects invalid nested activity JSON before insertion" do
    data = activity_data() |> Map.put("object", %{"content" => "bad" <> <<0>>})
    assert {:error, %Ecto.Changeset{}} = insert_activity(data)
  end

  test "activity recipients obey PostgreSQL text safety" do
    for recipient <- [@actor <> <<0>>, <<255>>] do
      assert {:error, %Ecto.Changeset{}} = insert_activity(activity_data(), [recipient])
    end
  end

  test "activity root ID objects return validation errors" do
    assert {:error, %Ecto.Changeset{}} = insert_activity(Map.put(activity_data(), "id", %{}))
  end

  test "idless legacy activity envelopes remain accepted" do
    assert {:ok, activity} = insert_activity(Map.delete(activity_data(), "id"))
    refute Map.has_key?(activity.data, "id")
  end

  test "stores all four actor references at their actual SQL ceiling" do
    params =
      remote_params()
      |> Map.merge(%{
        ap_id: reference(255),
        follower_address: reference(255),
        following_address: reference(255),
        featured_address: reference(255)
      })

    assert {:ok, user} = insert_remote(params)

    for field <- [:ap_id, :follower_address, :following_address, :featured_address] do
      assert Map.fetch!(Repo.get!(User, user.id), field) == params[field]
    end

    assert User.get_by_ap_id(params.ap_id).id == user.id
  end

  test "remote actor IDs can reach their SQL character ceiling" do
    params = remote_params() |> Map.put(:ap_id, reference(255))
    assert {:ok, user} = insert_remote(params)
    assert user.ap_id == params.ap_id
  end

  test "overlong actor IDs are rejected without new user rows" do
    assert_remote_rejected(Map.put(remote_params(), :ap_id, reference(256)))
  end

  test "case-insensitive remote nicknames have an index byte budget" do
    nickname = String.duplicate("n", 2_049) <> "@remote.example"
    assert_remote_rejected(Map.put(remote_params(), :nickname, nickname))
  end

  test "optional actor references reject NUL and invalid UTF-8" do
    for field <- [
          :inbox,
          :shared_inbox,
          :outbox_address,
          :attributed_to_address,
          :uri,
          :follower_address,
          :following_address,
          :featured_address
        ],
        value <- [@actor <> <<0>>, <<255>>] do
      assert_remote_rejected(Map.put(remote_params(), field, value))
    end
  end

  test "collection references obey the object identifier byte budget" do
    for field <- [:follower_address, :following_address, :featured_address] do
      assert_remote_rejected(Map.put(remote_params(), field, reference(2_049)))
    end
  end

  test "unindexed advertised endpoints retain a generous byte budget" do
    params =
      Enum.reduce(
        [:inbox, :shared_inbox, :outbox_address, :attributed_to_address, :uri],
        remote_params(),
        fn field, params -> Map.put(params, field, reference(8_192)) end
      )

    assert {:ok, user} = insert_remote(params)
    assert user.inbox == params.inbox
    assert user.uri == params.uri
  end

  test "oversized advertised endpoints are rejected before SQL" do
    for field <- [:inbox, :shared_inbox, :outbox_address, :attributed_to_address, :uri] do
      assert_remote_rejected(Map.put(remote_params(), field, reference(8_193)))
    end
  end

  test "absent optional actor references remain absent" do
    params =
      Map.merge(remote_params(), %{
        inbox: nil,
        following_address: nil,
        featured_address: nil,
        follower_address: nil
      })

    assert {:ok, user} = insert_remote(params)
    assert is_nil(user.inbox)
    assert is_nil(user.follower_address)
    assert is_nil(user.following_address)
    assert is_nil(user.featured_address)
  end

  test "remote text and public keys reject NUL rather than reaching SQL" do
    for field <- [:name, :bio, :raw_bio, :public_key] do
      assert_remote_rejected(Map.put(remote_params(), field, "bad" <> <<0>>))
    end
  end

  test "display truncation cannot hide malformed original actor text" do
    assert_remote_rejected(Map.put(remote_params(), :name, String.duplicate("n", 200) <> <<255>>))
    assert_remote_rejected(Map.put(remote_params(), :bio, String.duplicate("b", 6_000) <> <<0>>))
  end

  test "remote avatar JSON rejects malformed nested metadata" do
    assert_remote_rejected(Map.put(remote_params(), :avatar, %{"url" => [%{"name" => <<255>>}]}))
    assert_remote_rejected(Map.put(remote_params(), :avatar, %{("bad" <> <<0>>) => "value"}))
  end

  test "international actor text and identifiers retain their original form" do
    params =
      remote_params()
      |> Map.merge(%{
        name: "Zo\u00eb",
        bio: "Caf\u00e9 e\u0301",
        ap_id: @actor <> "/" <> String.duplicate("\u00e9", 200)
      })

    assert {:ok, user} = insert_remote(params)
    assert user.name == params.name
    assert user.bio == params.bio
    assert user.ap_id == params.ap_id
  end

  test "unsafe direct lookups do not poison the SQL transaction" do
    for value <- [nil, %{}, @actor <> <<0>>, <<255>>] do
      assert is_nil(Object.get_by_ap_id(value))
      assert is_nil(Activity.get_by_ap_id(value))
      assert is_nil(Activity.get_by_ap_id_with_object(value))
      assert is_nil(User.get_by_ap_id(value))
      assert is_nil(User.get_by_uri(value))
    end

    assert Repo.query!("SELECT 1").rows == [[1]]
  end

  test "unsafe cached lookups return before cache or SQL access" do
    for value <- [nil, @actor <> <<0>>, <<255>>] do
      assert is_nil(Object.get_cached_by_ap_id(value))
      assert is_nil(User.get_cached_by_ap_id(value))
    end

    assert Repo.query!("SELECT 1").rows == [[1]]
  end

  test "bulk actor lookup preserves valid IDs while excluding unsafe bindings" do
    assert {:ok, user} = insert_remote(remote_params())
    assert [found] = User.get_all_by_ap_id([user.ap_id, nil, %{}, <<255>>, @actor <> <<0>>])
    assert found.id == user.id
    assert User.get_all_by_ap_id(nil) == []
  end

  test "legacy longer cached identifiers are not hidden by insertion budgets" do
    id = reference(2_049)
    object = Repo.insert!(%Object{data: note(id)})
    activity = Repo.insert!(%Activity{actor: @actor, data: activity_data(id)})
    assert {:ok, user} = remote_params() |> Map.put(:uri, id) |> insert_remote()
    assert Object.get_by_ap_id(id).id == object.id
    assert Object.get_cached_by_ap_id(id).id == object.id
    assert Activity.get_by_ap_id(id).id == activity.id
    assert User.get_by_uri(id).id == user.id
    assert User.get_cached_by_ap_id(user.ap_id).id == user.id
  end

  test "combining characters are bounded by SQL code points not graphemes" do
    value = "https://remote.example/" <> String.duplicate("e\u0301", 116)
    assert length(String.codepoints(value)) == 255
    assert String.length(value) < 255

    for field <- [:ap_id, :follower_address, :following_address, :featured_address] do
      params = Map.put(remote_params(), field, value)
      assert {:ok, _user} = insert_remote(params)
      assert_remote_rejected(Map.put(remote_params(), field, value <> "e\u0301"))
    end
  end

  test "actor column budgets remain aligned with the existing SQL schema" do
    rows =
      Repo.query!(
        "SELECT column_name,udt_name,character_maximum_length FROM information_schema.columns WHERE table_schema='public' AND table_name='users' AND column_name IN ('ap_id','follower_address','following_address','featured_address','nickname') ORDER BY column_name"
      ).rows

    assert rows == [
             ["ap_id", "varchar", 255],
             ["featured_address", "varchar", 255],
             ["follower_address", "varchar", 255],
             ["following_address", "varchar", 255],
             ["nickname", "citext", nil]
           ]
  end

  test "typed actor timestamps remain valid through the storage boundary" do
    timestamp = ~N[2026-10-09 00:00:00.000000]
    assert JSONSafety.storable?(timestamp)

    assert {:ok, user} =
             remote_params() |> Map.put(:last_refreshed_at, timestamp) |> insert_remote()

    assert user.last_refreshed_at == timestamp
  end

  test "nickname lookup retains its existing case-insensitive behavior" do
    params = remote_params() |> Map.put(:nickname, "CaseReader@remote.example")
    assert {:ok, user} = insert_remote(params)
    assert Repo.get_by!(User, nickname: "casereader@REMOTE.EXAMPLE").id == user.id
  end

  test "receiver cancels new deterministic storage changeset failures" do
    changeset = Object.change(%Object{}, %{data: note(@actor <> <<0>>)})

    with_mock Federator, [:passthrough],
      perform: fn :incoming_ap_doc, _params -> {:error, changeset} end do
      assert {:cancel, {:error, ^changeset}} =
               ReceiverWorker.perform(%Oban.Job{
                 args: %{
                   "op" => "incoming_ap_doc",
                   "params" => %{"type" => "Create", "actor" => @actor}
                 },
                 attempt: 1,
                 max_attempts: 3
               })
    end
  end

  test "receiver preserves retryable serialization failures" do
    error = %Postgrex.Error{postgres: %{code: :serialization_failure}}

    with_mock Federator, [:passthrough],
      perform: fn :incoming_ap_doc, _params -> {:error, error} end do
      assert {:error, ^error} =
               ReceiverWorker.perform(%Oban.Job{
                 args: %{
                   "op" => "incoming_ap_doc",
                   "params" => %{"type" => "Create", "actor" => @actor}
                 },
                 attempt: 1,
                 max_attempts: 3
               })
    end
  end

  test "receiver cancels PostgreSQL data exceptions without retaining payload text" do
    error =
      %Postgrex.Error{
        message: "private remote value",
        postgres: %{code: :string_data_right_truncation}
      }

    log =
      capture_log(fn ->
        with_mock Federator, [:passthrough],
          perform: fn :incoming_ap_doc, _params -> {:error, {:validate, {:error, error}}} end do
          assert {:cancel, {:terminal_database_data_error, "22001"}} =
                   ReceiverWorker.perform(%Oban.Job{
                     args: %{
                       "op" => "incoming_ap_doc",
                       "params" => %{"type" => "Create", "actor" => @actor}
                     },
                     attempt: 1,
                     max_attempts: 3
                   })
        end
      end)

    refute log =~ "private remote value"
  end

  test "receiver cancels raised PostgreSQL data exceptions and preserves other exceptions" do
    data_error = %Postgrex.Error{postgres: %{code: :string_data_right_truncation}}

    with_mock Federator, [:passthrough],
      perform: fn :incoming_ap_doc, _params -> raise data_error end do
      assert {:cancel, {:terminal_database_data_error, "22001"}} =
               ReceiverWorker.perform(%Oban.Job{
                 args: %{
                   "op" => "incoming_ap_doc",
                   "params" => %{"type" => "Create", "actor" => @actor}
                 },
                 attempt: 1,
                 max_attempts: 3
               })
    end

    transient_error = %Postgrex.Error{
      postgres: %{
        severity: "ERROR",
        pg_code: "40001",
        code: :serialization_failure,
        message: "could not serialize access due to concurrent update"
      }
    }

    with_mock Federator, [:passthrough],
      perform: fn :incoming_ap_doc, _params -> raise transient_error end do
      assert_raise Postgrex.Error, fn ->
        ReceiverWorker.perform(%Oban.Job{
          args: %{
            "op" => "incoming_ap_doc",
            "params" => %{"type" => "Create", "actor" => @actor}
          },
          attempt: 1,
          max_attempts: 3
        })
      end
    end
  end

  test "remote fetcher cancels a direct storage changeset and retains diagnostics" do
    changeset = Object.change(%Object{}, %{data: note(@actor <> <<0>>)})
    {result, log} = fetch_result({:error, changeset})
    assert result == {:cancel, :remote_object_validation_failed}
    assert log =~ "Remote ActivityPub object validation failed"
    assert log =~ "contains invalid"
  end

  test "remote fetcher cancels persistence-wrapper storage validation" do
    changeset = Object.change(%Object{}, %{data: note(reference(2_049))})

    {result, _log} =
      fetch_result({:error, {:transmogrifier, {:error, {:persist, {:error, changeset}}}}})

    assert result == {:cancel, :remote_object_validation_failed}
  end

  test "remote fetcher cancels a direct transmogrifier changeset" do
    changeset = Object.change(%Object{}, %{data: Map.put(note(), "content", <<255>>)})
    {result, _log} = fetch_result({:error, {:transmogrifier, {:error, changeset}}})
    assert result == {:cancel, :remote_object_validation_failed}
  end

  test "ordinary validator changesets retain terminal classification" do
    changeset = Object.change(%Object{}, %{data: note(reference(2_049))})

    {result, _log} =
      fetch_result({:error, {:transmogrifier, {:error, {:validate, {:error, changeset}}}}})

    assert result == {:cancel, :remote_object_validation_failed}
  end

  test "remote fetcher keeps JSON storage refusals terminal" do
    {result, _log} = fetch_result({:error, :invalid_json_value})
    assert result == {:cancel, :invalid_json_value}
  end

  test "remote fetcher does not turn recoverable transport errors terminal" do
    {result, _log} = fetch_result({:error, :timeout})
    assert result == {:error, :timeout}
  end

  test "remote fetcher preserves serialization errors for retry" do
    error = %Postgrex.Error{postgres: %{code: :serialization_failure}}
    {result, _log} = fetch_result({:error, error})
    assert result == {:error, error}
  end

  defp reference(bytes) do
    prefix = "https://remote.example/"
    prefix <> String.duplicate("x", bytes - byte_size(prefix))
  end

  defp note(id \\ @actor <> "/object") do
    %{"id" => id, "type" => "Note", "actor" => @actor, "content" => "A note"}
  end

  defp activity_data(id \\ @actor <> "/activity") do
    %{"id" => id, "type" => "Create", "actor" => @actor, "object" => @actor <> "/object"}
  end

  defp insert_activity(data, recipients \\ [@actor]) do
    %Activity{actor: @actor}
    |> Activity.change(%{data: data, recipients: recipients})
    |> Repo.insert()
  end

  defp remote_params do
    unique = Integer.to_string(System.unique_integer([:positive]))

    %{
      ap_id: @actor <> "/" <> unique,
      nickname: "reader" <> unique <> "@remote.example",
      name: "A reader",
      local: false
    }
  end

  defp insert_remote(params), do: params |> User.remote_user_changeset() |> Repo.insert()

  defp assert_object_rejected(data) do
    before = counts()
    assert {:error, %Ecto.Changeset{valid?: false}} = Object.create(data)
    assert counts() == before
  end

  defp assert_remote_rejected(params) do
    before = counts()
    assert {:error, %Ecto.Changeset{valid?: false}} = insert_remote(params)
    assert counts() == before
  end

  defp counts do
    %{
      objects: Repo.aggregate(Object, :count, :id),
      activities: Repo.aggregate(Activity, :count, :id),
      users: Repo.aggregate(User, :count, :id),
      tags: Repo.aggregate(Hashtag, :count, :id),
      jobs: Repo.aggregate(Oban.Job, :count, :id)
    }
  end

  defp fetch_result(result) do
    parent = self()

    mocks = [
      {BridgyCompat, [:passthrough], [fetch_native_object: fn _id -> :not_applicable end]},
      {MostrCompat, [:passthrough], [fetch_native_object: fn _id -> :not_applicable end]},
      {Fetcher, [:passthrough], [fetch_object_from_id: fn _id, _options -> result end]}
    ]

    log =
      capture_log(fn ->
        with_mocks mocks do
          job = %Oban.Job{
            args: %{"op" => "fetch_remote", "id" => @actor <> "/fetch"},
            attempt: 1,
            max_attempts: 3
          }

          send(parent, {:fetch_result, RemoteFetcherWorker.perform(job)})
        end
      end)

    assert_receive {:fetch_result, actual}
    {actual, log}
  end
end

# end of decoded_storage_boundary_test.exs
