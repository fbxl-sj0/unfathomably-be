# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.ApplicationRequirementsTest do
  use Pleroma.DataCase

  import ExUnit.CaptureLog
  import Mock

  alias Pleroma.ApplicationRequirements
  alias Pleroma.Repo

  describe "online index startup compatibility" do
    setup do
      clear_config([:i_am_aware_this_may_cause_data_loss, :disable_migration_check], false)
    end

    test "the two audited additive indexes may finish after startup" do
      migrations = [
        {:down, 20_261_020_160_000, "add_summary_fts_index"},
        {:down, 20_261_022_120_000, "index_nostr_tag_candidates"}
      ]

      log = check_migration_list(migrations, :ok)
      assert log =~ "add_summary_fts_index"
      assert log =~ "index_nostr_tag_candidates"
    end

    test "a required table remains fatal alongside an online index" do
      migrations = [
        {:down, 20_261_020_160_000, "add_summary_fts_index"},
        {:down, 20_261_022_170_000, "create_shared_rate_limit_counters"}
      ]

      log = check_migration_list(migrations, {:error, "Unapplied Migrations detected"})
      assert log =~ "create_shared_rate_limit_counters"
    end

    test "future index migrations still require review before deferral" do
      check_migration_list(
        [{:down, 20_261_024_120_000, "add_another_index"}],
        {:error, "Unapplied Migrations detected"}
      )
    end

    test "a known version with a different migration name is not exempt" do
      check_migration_list(
        [{:down, 20_261_020_160_000, "alter_required_schema"}],
        {:error, "Unapplied Migrations detected"}
      )
    end

    defp check_migration_list(migrations, expected) do
      with_mock Ecto.Migrator, [:passthrough],
        with_repo: fn repo, fun -> {:ok, fun.(repo), []} end,
        migrations: fn Repo -> migrations end do
        capture_log(fn ->
          assert ApplicationRequirements.check_migrations_applied!(:ok) == expected
        end)
      end
    end
  end

  describe "check_html_parser!/1" do
    test "exercises the generated selector lexer" do
      assert :ok = ApplicationRequirements.check_html_parser!(:ok)
    end

    test "returns an actionable error for missing generated runtime code" do
      with_mock Floki, [:passthrough],
        attribute: fn _document, _selector, _attribute ->
          raise UndefinedFunctionError,
            module: :floki_selector_lexer,
            function: :string,
            arity: 1
        end do
        assert {:error, message} = ApplicationRequirements.check_html_parser!(:ok)
        assert message =~ "mix deps.compile floki --force"
      end
    end

    test "preserves an earlier requirements failure" do
      assert {:error, :earlier_failure} =
               ApplicationRequirements.check_html_parser!({:error, :earlier_failure})
    end
  end

  describe "check_repo_pool_size!/1" do
    test "raises if the pool size is unexpected" do
      clear_config([Pleroma.Repo, :pool_size], 11)
      clear_config([:dangerzone, :override_repo_pool_size], false)

      assert_raise Pleroma.ApplicationRequirements.VerifyError,
                   "Repo.pool_size different than recommended value.",
                   fn ->
                     capture_log(&Pleroma.ApplicationRequirements.verify!/0)
                   end
    end

    test "doesn't raise if the pool size is unexpected but the respective flag is set" do
      clear_config([Pleroma.Repo, :pool_size], 11)
      clear_config([:dangerzone, :override_repo_pool_size], true)

      assert Pleroma.ApplicationRequirements.verify!() == :ok
    end
  end

  describe "check_welcome_message_config!/1" do
    setup do: clear_config([:welcome])
    setup do: clear_config([Pleroma.Emails.Mailer])

    test "warns if welcome email enabled but mail disabled" do
      clear_config([:welcome, :email, :enabled], true)
      clear_config([Pleroma.Emails.Mailer, :enabled], false)

      assert capture_log(fn ->
               assert Pleroma.ApplicationRequirements.verify!() == :ok
             end) =~ "Welcome emails will NOT be sent"
    end
  end

  describe "check_confirmation_accounts!" do
    setup_with_mocks([
      {Pleroma.ApplicationRequirements, [:passthrough],
       [
         check_migrations_applied!: fn _ -> :ok end
       ]}
    ]) do
      :ok
    end

    setup do: clear_config([:instance, :account_activation_required])

    test "warns if account confirmation is required but mailer isn't enabled" do
      clear_config([:instance, :account_activation_required], true)
      clear_config([Pleroma.Emails.Mailer, :enabled], false)

      assert capture_log(fn ->
               assert Pleroma.ApplicationRequirements.verify!() == :ok
             end) =~ "Users will NOT be able to confirm their accounts"
    end

    test "doesn't do anything if account confirmation is disabled" do
      clear_config([:instance, :account_activation_required], false)
      clear_config([Pleroma.Emails.Mailer, :enabled], false)
      assert Pleroma.ApplicationRequirements.verify!() == :ok
    end

    test "doesn't do anything if account confirmation is required and mailer is enabled" do
      clear_config([:instance, :account_activation_required], true)
      clear_config([Pleroma.Emails.Mailer, :enabled], true)
      assert Pleroma.ApplicationRequirements.verify!() == :ok
    end
  end

  describe "check_rum!" do
    setup_with_mocks([
      {Pleroma.ApplicationRequirements, [:passthrough],
       [check_migrations_applied!: fn _ -> :ok end]}
    ]) do
      :ok
    end

    setup do: clear_config([:database, :rum_enabled])

    test "raises if rum is enabled and detects unapplied rum migrations" do
      clear_config([:database, :rum_enabled], true)

      with_mocks([{Repo, [:passthrough], [exists?: fn _, _ -> false end]}]) do
        assert_raise ApplicationRequirements.VerifyError,
                     "Unapplied RUM Migrations detected",
                     fn ->
                       capture_log(&ApplicationRequirements.verify!/0)
                     end
      end
    end

    test "raises if rum is disabled and detects rum migrations" do
      clear_config([:database, :rum_enabled], false)

      with_mocks([{Repo, [:passthrough], [exists?: fn _, _ -> true end]}]) do
        assert_raise ApplicationRequirements.VerifyError,
                     "RUM Migrations detected",
                     fn ->
                       capture_log(&ApplicationRequirements.verify!/0)
                     end
      end
    end

    test "doesn't do anything if rum enabled and applied migrations" do
      clear_config([:database, :rum_enabled], true)

      with_mocks([{Repo, [:passthrough], [exists?: fn _, _ -> true end]}]) do
        assert ApplicationRequirements.verify!() == :ok
      end
    end

    test "doesn't do anything if rum disabled" do
      clear_config([:database, :rum_enabled], false)

      with_mocks([{Repo, [:passthrough], [exists?: fn _, _ -> false end]}]) do
        assert ApplicationRequirements.verify!() == :ok
      end
    end
  end

  describe "check_migrations_applied!" do
    setup_with_mocks([
      {Ecto.Migrator, [],
       [
         with_repo: fn repo, fun -> passthrough([repo, fun]) end,
         migrations: fn Repo ->
           [
             {:up, 20_191_128_153_944, "fix_missing_following_count"},
             {:up, 20_191_203_043_610, "create_report_notes"},
             {:down, 20_191_220_174_645, "add_scopes_to_pleroma_feo_auth_records"}
           ]
         end
       ]}
    ]) do
      :ok
    end

    setup do: clear_config([:i_am_aware_this_may_cause_data_loss, :disable_migration_check])

    test "raises if it detects unapplied migrations" do
      assert_raise ApplicationRequirements.VerifyError,
                   "Unapplied Migrations detected",
                   fn ->
                     capture_log(&ApplicationRequirements.verify!/0)
                   end
    end

    test "doesn't do anything if disabled" do
      clear_config([:i_am_aware_this_may_cause_data_loss, :disable_migration_check], true)

      assert :ok == ApplicationRequirements.verify!()
    end
  end
end

# end of application_requirements_test.exs
