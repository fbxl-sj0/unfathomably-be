# Project: Unfathomably external identity integrity
# File: provider_registration_integrity_test.exs
# Purpose: Keep provider discovery and account provisioning repeat-safe.
# Responsibilities: Verify identity reuse, validation and transactional binding.
# Does not contact identity providers or qualify browser callback sessions.

defmodule Pleroma.Web.Auth.ProviderRegistrationIntegrityTest do
  use ExUnit.Case, async: false

  import Ecto.Query
  import Pleroma.Factory
  import Pleroma.Tests.Helpers

  alias Ecto.Adapters.SQL.Sandbox
  alias Pleroma.Config
  alias Pleroma.Registration
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.Auth.PleromaAuthenticator

  setup context do
    Sandbox.mode(Repo, :manual)
    unless context[:independent], do: Sandbox.checkout(Repo)
    clear_config([:instance, :extended_nickname_format], true)
    clear_config([:instance, :account_activation_required], false)
    clear_config([:instance, :account_approval_required], false)
    :ok
  end

  defp identity, do: "native140#{System.unique_integer([:positive])}"

  defp registration(attrs \\ %{}) do
    nickname = identity()

    params =
      Map.merge(
        %{
          provider: "native140",
          uid: identity(),
          info: %{"nickname" => nickname, "email" => "#{nickname}@example.org"}
        },
        attrs
      )

    %Registration{} |> Registration.changeset(params) |> Repo.insert!()
  end

  defp callback(provider, uid, nickname) do
    %Plug.Conn{
      assigns: %{
        ueberauth_auth: %{
          provider: provider,
          uid: uid,
          info: %{
            nickname: nickname,
            email: "#{nickname}@example.org",
            name: nickname,
            description: ""
          }
        }
      }
    }
  end

  defp form(attrs), do: %Plug.Conn{params: %{"authorization" => attrs}}

  defp provision(registration, attrs \\ %{}),
    do: PleromaAuthenticator.create_from_registration(form(attrs), registration)

  defp independently(operation) do
    :ok = Sandbox.checkout(Repo, sandbox: false)

    try do
      operation.()
    after
      Sandbox.checkin(Repo)
    end
  end

  # Sharing a sandbox connection would serialize both callbacks before they
  # reached PostgreSQL. Each writer below owns a separate committed connection.
  defp race(operation) do
    parent = self()

    tasks =
      for index <- 1..2 do
        Task.async(fn ->
          independently(fn ->
            %{rows: [[backend]]} = Repo.query!("SELECT pg_backend_pid()")
            send(parent, {:ready, self(), backend})

            receive do
              :go -> operation.(index)
            after
              5_000 -> raise "Independent callback did not receive its start signal"
            end
          end)
        end)
      end

    try do
      backends =
        for _ <- tasks do
          receive do
            {:ready, pid, backend} -> {pid, backend}
          after
            5_000 -> flunk("Independent callback did not acquire a connection")
          end
        end

      assert length(Enum.uniq(Enum.map(backends, &elem(&1, 1)))) == 2
      Enum.each(backends, fn {pid, _} -> send(pid, :go) end)
      Enum.map(tasks, &Task.await(&1, 15_000))
    after
      Enum.each(tasks, fn task ->
        if Process.alive?(task.pid), do: Task.shutdown(task, :brutal_kill)
      end)
    end
  end

  test "legacy structured and null provider metadata has safe text prefills" do
    record =
      registration(%{
        info: %{
          "nickname" => %{},
          "email" => ["claim@example.org"],
          "name" => 42,
          "description" => false
        }
      })

    for accessor <- [:nickname, :email, :name, :description] do
      assert apply(Registration, accessor, [record]) == nil
      assert apply(Registration, accessor, [%Registration{info: nil}, "fallback"]) == "fallback"
    end

    assert Repo.get(Registration, record.id).info == record.info
  end

  test "provider metadata email does not merge a new subject into an existing account" do
    user = insert(:user)
    record = registration(%{info: %{"nickname" => identity(), "email" => user.email}})
    assert {:error, %Ecto.Changeset{}} = provision(record)
    assert Repo.get(Registration, record.id).user_id == nil
    assert Repo.get(User, user.id).id == user.id
  end

  test "first contact returns the persisted provider identity" do
    uid = identity()

    assert {:ok, record} =
             PleromaAuthenticator.get_registration(callback(:native140, uid, identity()))

    assert Repo.get(Registration, record.id) == record
    assert record.provider == "native140"
    assert record.uid == uid
  end

  test "a repeated callback preserves the existing identity and info" do
    record = registration()

    assert {:ok, same} =
             PleromaAuthenticator.get_registration(callback(:native140, record.uid, identity()))

    assert same.id == record.id
    assert same.info == record.info
  end

  test "equal provider user ids from different providers are not merged" do
    uid = identity()

    assert {:ok, first} =
             PleromaAuthenticator.get_registration(callback(:native140, uid, identity()))

    assert {:ok, second} =
             PleromaAuthenticator.get_registration(callback(:native140_other, uid, identity()))

    refute first.id == second.id
  end

  test "missing provider identity remains an ordinary credentials error" do
    assert {:error, :missing_uid} =
             PleromaAuthenticator.get_registration(callback(:native140, nil, identity()))
  end

  test "integer subjects retain their provider-scoped identity" do
    assert {:ok, record} =
             PleromaAuthenticator.get_registration(callback(:native140, 12_345, identity()))

    assert record.uid == "12345"
  end

  test "Unicode identity limits match database code points rather than bytes or graphemes" do
    uid = String.duplicate("\u00E9", 255)

    assert {:ok, record} =
             PleromaAuthenticator.get_registration(callback(:native140, uid, identity()))

    assert record.uid == uid

    for invalid <- [String.duplicate("x", 256), String.duplicate("e\u0301", 128)] do
      assert {:error, :invalid_provider_identity} =
               PleromaAuthenticator.get_registration(callback(:native140, invalid, identity()))
    end
  end

  test "malformed subjects and providers fail without conversions or inserts" do
    for {provider, uid} <- [
          {nil, "subject"},
          {true, "subject"},
          {%{}, "subject"},
          {:native140, %{}},
          {:native140, []},
          {:native140, true},
          {:native140, " "},
          {:native140, "subject\n"},
          {:native140, String.duplicate("x", 513)}
        ] do
      assert {:error, :invalid_provider_identity} =
               PleromaAuthenticator.get_registration(callback(provider, uid, identity()))
    end
  end

  test "structured optional provider metadata is not copied to registration forms" do
    conn = callback(:native140, identity(), identity())

    conn =
      put_in(conn.assigns.ueberauth_auth.info, %{
        nickname: %{},
        email: ["claim@example.org"],
        name: 17,
        description: false
      })

    assert {:ok, record} = PleromaAuthenticator.get_registration(conn)
    assert Enum.all?(Map.values(record.info), &is_nil/1)
  end

  test "email activation applies to external signup and queues one durable confirmation" do
    Config.put([:instance, :account_activation_required], true)
    record = registration()
    replacement = "#{identity()}@example.org"
    before = Repo.aggregate(Oban.Job, :count)
    assert {:ok, user} = provision(record, %{"email" => replacement})
    refute user.is_confirmed
    assert user.email == replacement
    assert User.account_status(user) == :confirmation_pending
    assert Repo.aggregate(Oban.Job, :count) == before + 1
    assert {:ok, retry} = provision(record)
    assert retry.id == user.id
    assert Repo.aggregate(Oban.Job, :count) == before + 1
  end

  test "activation-required external signup cannot create an unconfirmable email-less account" do
    Config.put([:instance, :account_activation_required], true)
    record = registration(%{info: %{"nickname" => identity()}})
    assert {:error, %Ecto.Changeset{errors: errors}} = provision(record)
    assert Keyword.has_key?(errors, :email)
    assert Repo.get(Registration, record.id).user_id == nil
  end

  test "an outer rollback removes external account, identity binding and confirmation job" do
    Config.put([:instance, :account_activation_required], true)
    record = registration()
    before = Repo.aggregate(Oban.Job, :count)

    assert {:error, :abort} =
             Repo.transaction(fn ->
               assert {:ok, user} = provision(record)
               refute user.is_confirmed
               Repo.rollback(:abort)
             end)

    assert Repo.get_by(User, nickname: record.info["nickname"]) == nil
    assert Repo.get(Registration, record.id).user_id == nil
    assert Repo.aggregate(Oban.Job, :count) == before
  end

  @tag :independent
  test "independent first-contact callbacks reuse one committed provider identity" do
    uid = identity()
    nickname = identity()

    on_exit(fn ->
      independently(fn -> Repo.delete_all(from(r in Registration, where: r.uid == ^uid)) end)
    end)

    results =
      race(fn _ -> PleromaAuthenticator.get_registration(callback(:native140, uid, nickname)) end)

    assert [{:ok, first}, {:ok, second}] = results
    assert first.id == second.id

    independently(fn ->
      assert Repo.aggregate(from(r in Registration, where: r.uid == ^uid), :count) == 1
    end)
  end

  test "provisioning commits the account and its provider binding together" do
    record = registration()
    assert {:ok, user} = provision(record)
    assert Repo.get(Registration, record.id).user_id == user.id
    assert Repo.get(User, user.id).nickname == record.info["nickname"]
  end

  test "configured extended nicknames preserve multiple underscores" do
    record = registration()
    nickname = "#{identity()}_first_last"
    assert {:ok, user} = provision(record, %{"nickname" => nickname})
    assert user.nickname == nickname
  end

  test "strict nickname policy returns a validation error without binding" do
    Config.put([:instance, :extended_nickname_format], false)
    record = registration()
    nickname = "#{identity()}_first_last"

    assert {:error, %Ecto.Changeset{}} = provision(record, %{"nickname" => nickname})
    assert Repo.get(Registration, record.id).user_id == nil
    assert Repo.get_by(User, nickname: nickname) == nil
  end

  test "an already bound provider identity returns its account instead of creating another" do
    user = insert(:user)
    record = registration(%{user_id: user.id})
    nickname = identity()

    assert {:ok, existing} = provision(record, %{"nickname" => nickname})
    assert existing.id == user.id
    assert Repo.get_by(User, nickname: nickname) == nil
  end

  test "a retry with an old unbound struct uses the current database binding" do
    record = registration()
    assert {:ok, first} = provision(record)
    assert {:ok, second} = provision(record, %{"nickname" => identity()})
    assert first.id == second.id
  end

  test "an unsaved provider registration returns a changeset error" do
    assert {:error, %Ecto.Changeset{}} =
             provision(%Registration{provider: "native140", uid: identity()})
  end

  test "a deleted provider registration does not create an orphan account" do
    record = registration()
    Repo.delete!(record)

    assert {:error, %Ecto.Changeset{}} = provision(record)
    assert Repo.get_by(User, nickname: record.info["nickname"]) == nil
  end

  test "a structured optional form value reaches normal changeset validation" do
    record = registration()

    assert {:error, %Ecto.Changeset{}} = provision(record, %{"name" => %{"unexpected" => true}})
    assert Repo.get(Registration, record.id).user_id == nil
    assert Repo.get_by(User, nickname: record.info["nickname"]) == nil
  end

  test "a nickname collision rolls back without binding the provider" do
    user = insert(:user)
    record = registration()

    assert {:error, %Ecto.Changeset{}} = provision(record, %{"nickname" => user.nickname})
    assert Repo.get(Registration, record.id).user_id == nil
  end

  test "a binding constraint failure rolls back the already inserted account" do
    record = registration(%{uid: "native140_binding_failure"})

    # A private test-only trigger supplies a failure between the two writes.
    # The surrounding SQL sandbox removes this DDL after the case finishes.
    Repo.query!("""
    CREATE FUNCTION pg_temp.native140_reject_binding() RETURNS trigger AS $$
    BEGIN
      IF NEW.uid = 'native140_binding_failure' AND NEW.user_id IS NOT NULL THEN
        RAISE EXCEPTION 'test binding failure'
          USING ERRCODE = '23503', CONSTRAINT = 'registrations_user_id_fkey';
      END IF;
      RETURN NEW;
    END;
    $$ LANGUAGE plpgsql;
    """)

    Repo.query!("""
    CREATE TRIGGER native140_binding_failure BEFORE UPDATE OF user_id ON registrations
      FOR EACH ROW EXECUTE FUNCTION pg_temp.native140_reject_binding();
    """)

    assert {:error, %Ecto.Changeset{}} = provision(record)
    assert Repo.get(Registration, record.id).user_id == nil
    assert Repo.get_by(User, nickname: record.info["nickname"]) == nil
  end

  @tag :independent
  test "independent provisioning callbacks bind one account despite different requested nicknames" do
    uid = identity()
    nicknames = [identity(), identity()]
    record = independently(fn -> registration(%{uid: uid}) end)

    on_exit(fn ->
      independently(fn ->
        Repo.delete_all(from(r in Registration, where: r.uid == ^uid))
        Repo.delete_all(from(u in User, where: u.nickname in ^nicknames))
      end)
    end)

    results =
      race(fn index ->
        provision(record, %{"nickname" => Enum.at(nicknames, index - 1)})
      end)

    assert [{:ok, first}, {:ok, second}] = results
    assert first.id == second.id

    independently(fn ->
      assert Repo.get(Registration, record.id).user_id == first.id
      assert Repo.aggregate(from(u in User, where: u.nickname in ^nicknames), :count) == 1
    end)
  end
end

# end of provider_registration_integrity_test.exs
