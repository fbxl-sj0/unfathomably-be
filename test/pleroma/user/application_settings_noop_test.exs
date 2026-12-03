# Project: Unfathomably application settings persistence
# File: application_settings_noop_test.exs
# Purpose: Keep semantically empty patches from creating unused app buckets.
# Responsibilities: Native patch results, SQL write observation and stored state.
# Does not emulate SQL or claim multi-node qualification.

defmodule Pleroma.User.ApplicationSettingsNoopTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.User
  alias Pleroma.User.ApplicationSettings

  import Pleroma.Factory

  test "an empty patch for an unseen application does not write the user row" do
    assert_no_write(%{})
  end

  test "deleting absent settings does not create an empty application" do
    assert_no_write(%{"absent" => nil})
  end

  defp assert_no_write(patch) do
    user = insert(:user, pleroma_settings_store: %{"reader" => %{"theme" => "dark"}})
    handler = {__MODULE__, make_ref()}
    event = (Repo.config()[:telemetry_prefix] || [:pleroma, :repo]) ++ [:query]

    :ok =
      :telemetry.attach(
        handler,
        event,
        fn _event, _measurements, metadata, pid ->
          if Regex.match?(~r/^UPDATE\s+"users"/i, metadata.query) do
            send(pid, {:empty_settings_user_update, metadata.query})
          end
        end,
        self()
      )

    on_exit(fn -> :telemetry.detach(handler) end)

    assert {:ok, %{}} = ApplicationSettings.update(user, "unused", patch)
    refute_receive {:empty_settings_user_update, _query}
    assert Repo.get!(User, user.id).pleroma_settings_store == user.pleroma_settings_store
  end
end

# end of application_settings_noop_test.exs
