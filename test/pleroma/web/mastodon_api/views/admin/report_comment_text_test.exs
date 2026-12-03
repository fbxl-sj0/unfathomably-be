# Unfathomably backend
# File: report_comment_text_test.exs
# Purpose: Exercise the additive report plaintext rendering template.
# Responsibilities: Preserve readable content without executable HTML elements.
# This file does not create reports, authorize staff or contact live peers.

defmodule Pleroma.Web.MastodonAPI.Admin.ReportCommentTextTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.MastodonAPI.Admin.ReportView

  test "decodes sanitized authored entities once" do
    assert ReportView.render("comment.text", %{content: "<p>Fish &amp; chips &lt;3</p>"}) ==
             "Fish & chips <3"
  end

  test "preserves paragraph and line break boundaries" do
    assert ReportView.render("comment.text", %{content: "<p>First<br>second</p><p>Third</p>"}) ==
             "First\nsecond\nThird"
  end

  test "preserves inline emphasis as readable text" do
    assert ReportView.render("comment.text", %{
             content: "<p>A <strong>serious</strong> report</p>"
           }) ==
             "A serious report"
  end

  test "preserves encoded tag-shaped evidence as literal text" do
    assert ReportView.render("comment.text", %{
             content: "<p>&lt;img src=x onerror=alert(1)&gt;</p>"
           }) == "<img src=x onerror=alert(1)>"
  end

  test "does not double decode authored entity notation" do
    assert ReportView.render("comment.text", %{content: "<p>&amp;lt;sample&amp;gt;</p>"}) ==
             "&lt;sample&gt;"
  end

  test "drops executable markup from an HTML report" do
    result = ReportView.render("comment.text", %{content: "<p>Spam</p><script>alert(1)</script>"})
    refute result =~ "<script"
    refute result =~ "<p>"
    assert result =~ "Spam"
  end

  test "does not confuse a tag-shaped attribute with report structure" do
    result = ReportView.render("comment.text", %{content: ~s(<p title="</p>">Reason</p>)})
    assert result == "Reason"
  end

  test "renders absent content as an empty string" do
    assert ReportView.render("comment.text", %{content: nil}) == ""
    assert ReportView.render("comment.text", %{}) == ""
  end

  test "renders malformed non-text content without a view exception" do
    for content <- [%{}, [], 42, false] do
      assert ReportView.render("comment.text", %{content: content}) == ""
    end
  end
end

# End of report_comment_text_test.exs
