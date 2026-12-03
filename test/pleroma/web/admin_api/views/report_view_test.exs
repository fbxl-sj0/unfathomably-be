# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: report_view_test.exs
# Purpose: Test staff report identity, immutable evidence and privacy; not live federation.

defmodule Pleroma.Web.AdminAPI.ReportViewTest do
  use Pleroma.DataCase, async: true

  import Pleroma.Factory

  alias Pleroma.Rule
  alias Pleroma.Web.AdminAPI
  alias Pleroma.Web.AdminAPI.Report
  alias Pleroma.Web.AdminAPI.ReportView
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.MastodonAPI
  alias Pleroma.Web.MastodonAPI.StatusView

  test "renders a report" do
    user = insert(:user)
    other_user = insert(:user)

    {:ok, activity} = CommonAPI.report(user, %{account_id: other_user.id})

    expected = %{
      content: nil,
      actor_ap_id: user.ap_id,
      account_ap_id: other_user.ap_id,
      actor:
        Map.merge(
          MastodonAPI.AccountView.render("show.json", %{user: user, skip_visibility_check: true}),
          AdminAPI.AccountView.render("show.json", %{user: user})
        ),
      account:
        Map.merge(
          MastodonAPI.AccountView.render("show.json", %{
            user: other_user,
            skip_visibility_check: true
          }),
          AdminAPI.AccountView.render("show.json", %{user: other_user})
        ),
      assigned_account: nil,
      statuses: [],
      notes: [],
      state: "open",
      id: activity.id,
      rules: []
    }

    result =
      render_report(activity)
      |> Map.delete(:created_at)

    assert result == expected
  end

  test "includes reported statuses" do
    user = insert(:user)
    other_user = insert(:user)
    {:ok, activity} = CommonAPI.post(other_user, %{status: "toot"})

    {:ok, report_activity} =
      CommonAPI.report(user, %{account_id: other_user.id, status_ids: [activity.id]})

    {:ok, _edited} = CommonAPI.update(other_user, activity, %{status: "Edited after reporting"})
    other_user = Pleroma.User.get_by_id(other_user.id)

    expected = %{
      content: nil,
      actor_ap_id: user.ap_id,
      account_ap_id: other_user.ap_id,
      actor:
        Map.merge(
          MastodonAPI.AccountView.render("show.json", %{user: user, skip_visibility_check: true}),
          AdminAPI.AccountView.render("show.json", %{user: user})
        ),
      account:
        Map.merge(
          MastodonAPI.AccountView.render("show.json", %{
            user: other_user,
            skip_visibility_check: true
          }),
          AdminAPI.AccountView.render("show.json", %{user: other_user})
        ),
      assigned_account: nil,
      statuses: [],
      state: "open",
      notes: [],
      id: report_activity.id,
      rules: []
    }

    result =
      render_report(report_activity)
      |> Map.delete(:created_at)

    assert Map.drop(result, [:statuses]) == Map.drop(expected, [:statuses])
    assert [snapshot] = result.statuses
    assert snapshot.uri == activity.data["object"]
    assert snapshot.account.id == other_user.id
    assert snapshot.content =~ "toot"
    refute snapshot.content =~ "Edited after reporting"
    refute snapshot.bookmarked
    refute snapshot.favourited
    assert is_nil(snapshot.pleroma.expires_at)
  end

  test "attributes a stored status snapshot to the reported account after its activity is gone" do
    reporter = insert(:user)
    reported = insert(:user)
    missing_status_id = "https://example.net/posts/#{System.unique_integer([:positive])}"

    report = %Pleroma.Activity{
      data: %{
        "actor" => reporter.ap_id,
        "object" => [
          reported.ap_id,
          %{
            "id" => missing_status_id,
            "content" => "Reported post",
            "published" => "2026-09-30T00:00:00Z"
          }
        ]
      }
    }

    assert %{statuses: [%Pleroma.Activity{} = snapshot]} = Report.extract_report_info(report)
    assert snapshot.data["actor"] == reported.ap_id
    assert snapshot.object.data["actor"] == reported.ap_id
    refute snapshot.data["actor"] == reporter.ap_id
  end

  test "renders report's state" do
    user = insert(:user)
    other_user = insert(:user)

    {:ok, activity} = CommonAPI.report(user, %{account_id: other_user.id})
    {:ok, activity} = CommonAPI.update_report_state(activity.id, "closed")

    assert %{state: "closed"} =
             render_report(activity)
  end

  test "renders report description" do
    user = insert(:user)
    other_user = insert(:user)

    {:ok, activity} =
      CommonAPI.report(user, %{
        account_id: other_user.id,
        comment: "posts are too good for this instance"
      })

    assert %{content: "posts are too good for this instance"} =
             render_report(activity)
  end

  test "sanitizes report description" do
    user = insert(:user)
    other_user = insert(:user)

    {:ok, activity} =
      CommonAPI.report(user, %{
        account_id: other_user.id,
        comment: ""
      })

    data = Map.put(activity.data, "content", "<script> alert('hecked :D:D:D:D:D:D:D') </script>")
    activity = Map.put(activity, :data, data)

    refute "<script> alert('hecked :D:D:D:D:D:D:D') </script>" ==
             render_report(activity)[:content]
  end

  test "preserves the target identity when the reported account no longer exists" do
    user = insert(:user)
    other_user = insert(:user)

    {:ok, activity} =
      CommonAPI.report(user, %{
        account_id: other_user.id,
        comment: ""
      })

    Pleroma.User.invalidate_cache(other_user)
    Pleroma.Repo.delete!(other_user)

    assert %{
             account: %{},
             account_ap_id: account_ap_id,
             actor_ap_id: actor_ap_id
           } = render_report(activity)

    assert account_ap_id == other_user.ap_id
    assert actor_ap_id == user.ap_id
  end

  test "reports are ordered newest first" do
    user = insert(:user)
    other_user = insert(:user)

    {:ok, report1} =
      CommonAPI.report(user, %{
        account_id: other_user.id,
        comment: "first report"
      })

    {:ok, report2} =
      CommonAPI.report(user, %{
        account_id: other_user.id,
        comment: "second report"
      })

    %{reports: rendered} =
      ReportView.render("index.json",
        reports: Pleroma.Web.ActivityPub.Utils.get_reports(%{}, 1, 50),
        for: insert(:user, is_admin: true)
      )

    assert report2.id == rendered |> Enum.at(0) |> Map.get(:id)
    assert report1.id == rendered |> Enum.at(1) |> Map.get(:id)
  end

  test "renders included rules" do
    user = insert(:user)
    other_user = insert(:user)

    %{id: id, text: text} = Rule.create(%{text: "Example rule"})

    {:ok, activity} =
      CommonAPI.report(user, %{
        account_id: other_user.id,
        rule_ids: [id]
      })

    assert %{rules: [%{id: ^id, text: ^text}]} =
             render_report(activity)
  end

  test "synthetic evidence is staff-only even for the reported author" do
    reporter = insert(:user)
    author = insert(:user)
    reviewer = insert(:user, is_admin: true)

    {:ok, post} =
      CommonAPI.post(author, %{
        status: "Retained evidence @#{reporter.nickname}",
        visibility: "private"
      })

    {:ok, report} = CommonAPI.report(reporter, %{account_id: author.id, status_ids: [post.id]})
    assert %{statuses: [evidence]} = Report.extract_report_info(report)

    for reader <- [nil, reporter, author, reviewer] do
      assert is_nil(StatusView.render("show.json", %{activity: evidence, for: reader}))
    end

    for reader <- [nil, reporter, author, %{reviewer | is_active: false}] do
      assert is_nil(StatusView.render("staff_snapshot.json", %{activity: evidence, for: reader}))
    end

    assert %{content: content} =
             StatusView.render("staff_snapshot.json", %{activity: evidence, for: reviewer})

    assert content =~ "Retained evidence"
  end

  test "a deleted target snapshot never becomes the reporting account" do
    reporter = insert(:user)
    actor = "https://example.invalid/users/deleted"

    report = %Pleroma.Activity{
      data: %{
        "actor" => reporter.ap_id,
        "object" => [
          actor,
          %{
            "id" => "https://example.invalid/posts/retained",
            "content" => "Deleted account evidence",
            "published" => "2026-09-30T00:00:00Z"
          }
        ]
      }
    }

    assert %{statuses: [evidence]} = Report.extract_report_info(report)
    assert evidence.actor == actor
    assert evidence.object.data["actor"] == actor

    assert %{account: account, content: content} =
             StatusView.render("staff_snapshot.json", %{
               activity: evidence,
               for: insert(:user, is_admin: true)
             })

    refute account.id == reporter.id
    assert content =~ "Deleted account evidence"
  end

  defp render_report(activity) do
    ReportView.render(
      "show.json",
      Map.put(Report.extract_report_info(activity), :for, insert(:user, is_admin: true))
    )
  end
end

# end of report_view_test.exs
