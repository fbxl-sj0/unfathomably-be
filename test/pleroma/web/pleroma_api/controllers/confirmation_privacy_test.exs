# Unfathomably BE: confirmation_privacy_test.exs
# Exercise confirmation acknowledgements, selected-target limits and identity ownership.
# Does not deliver email or create production accounts.

defmodule Pleroma.Web.PleromaAPI.ConfirmationPrivacyTest do
  use Pleroma.Web.ConnCase

  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.TwitterAPI.TwitterAPI

  import Ecto.Query
  import Pleroma.Factory

  @path "/api/v1/pleroma/accounts/confirmation_resend"

  setup do
    clear_config([:instance, :account_activation_required], true)
    clear_config([:rate_limit, :account_confirmation_resend], {60_000, 1_000})
    clear_config([:rate_limit, :account_confirmation_resend_target], {60_000, 1_000})
    :ok
  end

  for key <- ["email", "nickname"] do
    test "unknown #{key} has the normal acknowledgement and queues no mail" do
      before = mail_count()
      target = "missing-#{System.unique_integer([:positive])}@example.test"
      conn = request(%{unquote(key) => target})
      assert response(conn, 204) == ""
      assert mail_count() == before
    end
  end

  for params <- [%{}, %{"email" => "   ", "nickname" => "\t"}] do
    test "missing or blank targets are safe: #{inspect(params)}" do
      before = mail_count()
      assert response(request(unquote(Macro.escape(params))), 204) == ""
      assert mail_count() == before
    end
  end

  test "confirmed local accounts get the same acknowledgement without mail" do
    user = insert(:user, is_confirmed: true)
    before = mail_count()
    assert response(request(%{"email" => user.email}), 204) == ""
    assert mail_count() == before
  end

  test "inactive pending accounts do not receive confirmation mail" do
    user = insert(:user, is_active: false, is_confirmed: false)
    before = mail_count()
    assert response(request(%{"email" => user.email}), 204) == ""
    assert mail_count() == before
  end

  test "remote accounts cannot trigger local confirmation mail" do
    user = insert(:user, local: false, is_confirmed: false)
    before = mail_count()
    assert response(request(%{"email" => user.email}), 204) == ""
    assert mail_count() == before
  end

  test "active local pending accounts still queue confirmation mail" do
    user = insert(:user, is_confirmed: false)
    before = mail_count()
    assert response(request(%{"email" => user.email}), 204) == ""
    assert mail_count() == before + 1
  end

  test "blank email falls back to the submitted nickname" do
    user = insert(:user, is_confirmed: false)
    before = mail_count()
    assert response(request(%{"email" => " ", "nickname" => user.nickname}), 204) == ""
    assert mail_count() == before + 1
  end

  test "changing an ignored nickname cannot bypass an email target limit" do
    clear_config([:rate_limit, :account_confirmation_resend_target], {60_000, 1})
    user = insert(:user, is_confirmed: false)
    before = mail_count()
    assert response(request(%{"email" => user.email, "nickname" => "first"}), 204) == ""
    assert response(request(%{"email" => user.email, "nickname" => "second"}), 429)
    assert mail_count() == before + 1
  end

  test "whitespace and case cannot bypass the selected target limit" do
    clear_config([:rate_limit, :account_confirmation_resend_target], {60_000, 1})
    user = insert(:user, is_confirmed: false)
    assert response(request(%{"email" => user.email}), 204) == ""
    assert response(request(%{"email" => " #{String.upcase(user.email)} "}), 429)
  end

  test "different selected targets retain independent budgets" do
    clear_config([:rate_limit, :account_confirmation_resend_target], {60_000, 1})
    suffix = System.unique_integer([:positive])
    assert response(request(%{"email" => "first-#{suffix}@example.test"}), 204) == ""
    assert response(request(%{"email" => "second-#{suffix}@example.test"}), 204) == ""
  end

  test "an unrelated user ID cannot select the confirmation recipient" do
    user = insert(:user, is_confirmed: false)
    before = mail_count()

    responses =
      for id <- [user.id, "missing-user"] do
        request(%{"for_user_id" => id}) |> json_response(400)
      end

    assert length(Enum.uniq(responses)) == 1
    assert mail_count() == before
  end

  test "registration cannot adopt another identity or caller-supplied privileges" do
    clear_config([:instance, :registrations_open], true)
    clear_config([:instance, :account_approval_required], false)
    target = insert(:user)
    suffix = System.unique_integer([:positive])
    email = "new-#{suffix}@example.test"

    assert {:ok, registered} =
             TwitterAPI.register_user(%{
               username: "new#{suffix}",
               email: email,
               password: "a long independent registration password",
               for_user_id: target.id,
               id: target.id,
               ap_id: target.ap_id,
               local: false,
               is_admin: true,
               is_moderator: true,
               is_confirmed: true
             })

    refute registered.id == target.id
    assert registered.email == email
    assert registered.local
    refute registered.is_admin
    refute registered.is_moderator
    refute registered.is_confirmed
    assert Repo.get!(User, target.id).email == target.email
  end

  defp request(params) do
    %{build_conn() | remote_ip: {198, 51, 100, 31}}
    |> post(@path <> "?" <> URI.encode_query(params))
  end

  defp mail_count do
    Repo.aggregate(
      from(job in Oban.Job, where: job.worker == "Pleroma.Workers.MailerWorker"),
      :count
    )
  end
end

# end of confirmation_privacy_test.exs
