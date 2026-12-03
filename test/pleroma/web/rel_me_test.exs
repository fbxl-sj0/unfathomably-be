# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably profile-link verification tests
# File: rel_me_test.exs
# Purpose: Exercise reciprocal-link parsing without contacting remote sites.
# Responsibilities: Header context, relative targets and HTML fallback regressions.
# Does not create production profiles or grant account ownership.

defmodule Pleroma.Web.RelMeTest do
  use Pleroma.DataCase

  setup_all do
    Tesla.Mock.mock_global(fn env -> apply(HttpRequestMock, :request, [env]) end)
    :ok
  end

  test "parse/1" do
    hrefs = ["https://social.example.org/users/lain"]

    assert Pleroma.Web.RelMe.parse("http://example.com/rel_me/null") == {:ok, []}

    assert {:ok, %Tesla.Env{status: 404}} =
             Pleroma.Web.RelMe.parse("http://example.com/rel_me/error")

    assert Pleroma.Web.RelMe.parse("http://example.com/rel_me/link") == {:ok, hrefs}
    assert Pleroma.Web.RelMe.parse("http://example.com/rel_me/anchor") == {:ok, hrefs}
    assert Pleroma.Web.RelMe.parse("http://example.com/rel_me/anchor_nofollow") == {:ok, hrefs}
    assert Pleroma.Web.RelMe.parse("http://example.com/rel_me/header") == {:ok, hrefs}
    assert Pleroma.Web.RelMe.parse("http://example.com/rel_me/header_spoof") == {:ok, []}
  end

  test "maybe_put_rel_me/2" do
    profile_urls = ["https://social.example.org/users/lain"]
    attr = "me"
    fallback = nil

    assert Pleroma.Web.RelMe.maybe_put_rel_me("http://example.com/rel_me/null", profile_urls) ==
             fallback

    assert Pleroma.Web.RelMe.maybe_put_rel_me("http://example.com/rel_me/error", profile_urls) ==
             fallback

    assert Pleroma.Web.RelMe.maybe_put_rel_me("http://example.com/rel_me/anchor", profile_urls) ==
             attr

    assert Pleroma.Web.RelMe.maybe_put_rel_me(
             "http://example.com/rel_me/anchor_nofollow",
             profile_urls
           ) == attr

    assert Pleroma.Web.RelMe.maybe_put_rel_me("http://example.com/rel_me/link", profile_urls) ==
             attr

    assert Pleroma.Web.RelMe.maybe_put_rel_me("http://example.com/rel_me/header", profile_urls) ==
             attr

    assert Pleroma.Web.RelMe.maybe_put_rel_me(
             "http://example.com/rel_me/header_spoof",
             profile_urls
           ) == fallback
  end

  test "relative header targets use the fetched page URL" do
    target = "https://example.com/articles/relative"
    profile = "https://example.com/profiles/lain"
    mock_link_response(target, "<../profiles/lain>; rel=me")

    assert Pleroma.Web.RelMe.parse(target) == {:ok, [profile]}
    assert Pleroma.Web.RelMe.maybe_put_rel_me(target, [profile]) == "me"
    assert Pleroma.Web.RelMe.maybe_put_rel_me(target, [profile <> "2"]) == nil
  end

  test "relative header targets use the final response URL after a redirect" do
    target = "https://example.com/redirected"
    final_url = "https://profile.example.org/articles/final"
    profile = "https://profile.example.org/profiles/lain"
    mock_link_response(final_url, "<../profiles/lain>; rel=me")

    assert Pleroma.Web.RelMe.parse(target) == {:ok, [profile]}
  end

  test "an anchor cannot assert another host's backlink" do
    target = "https://example.com/headers/cross-host-anchor"
    profile = "https://social.example.org/users/lain"
    mock_link_response(target, ~s(<#{profile}>; rel=me; anchor="https://other.example/"))

    assert Pleroma.Web.RelMe.parse(target) == {:ok, []}
    assert Pleroma.Web.RelMe.maybe_put_rel_me(target, [profile]) == nil
  end

  test "an anchor cannot assert another page's backlink on the same host" do
    target = "https://example.com/headers/different-page-anchor"
    profile = "https://social.example.org/users/lain"
    mock_link_response(target, ~s(<#{profile}>; rel=me; anchor="/another-page"))

    assert Pleroma.Web.RelMe.parse(target) == {:ok, []}
  end

  test "an anchor identifying the actual response context remains valid" do
    target = "https://example.com/headers/same-context-anchor"
    profile = "https://social.example.org/users/lain"
    mock_link_response(target, ~s(<#{profile}>; rel=me; anchor="/headers/same-context-anchor"))

    assert Pleroma.Web.RelMe.parse(target) == {:ok, [profile]}
  end

  test "a fragment anchor does not prove a backlink for the entire page" do
    target = "https://example.com/headers/fragment-anchor"
    profile = "https://social.example.org/users/lain"
    mock_link_response(target, ~s(<#{profile}>; rel=me; anchor="#other-context"))

    assert Pleroma.Web.RelMe.parse(target) == {:ok, []}
  end

  test "an invalid header target does not hide a valid separate backlink" do
    target = "https://example.com/headers/invalid-target"
    profile = "https://social.example.org/users/lain"
    mock_link_response(target, ~s|<javascript:alert(1)>; rel=me, <#{profile}>; rel=me|)

    assert Pleroma.Web.RelMe.parse(target) == {:ok, [profile]}
  end

  test "rejected anchored headers do not suppress HTML backlinks" do
    target = "https://example.com/headers/html-fallback"
    profile = "https://social.example.org/users/lain"

    mock_link_response(
      target,
      ~s(<#{profile}>; rel=me; anchor="https://other.example/"),
      ~s(<a href="#{profile}" rel="me">Profile</a>)
    )

    assert Pleroma.Web.RelMe.parse(target) == {:ok, [profile]}
  end

  test "quoted commas and semicolons cannot manufacture header backlinks" do
    target = "https://example.com/headers/quoted-title"
    profile = "https://social.example.org/users/lain"

    mock_link_response(
      target,
      ~s(<https://other.example/>; title="separator, <#{profile}>; rel=me"; rel=next)
    )

    assert Pleroma.Web.RelMe.parse(target) == {:ok, []}
  end

  defp mock_link_response(response_url, link, body \\ "") do
    Tesla.Mock.mock(fn %Tesla.Env{} = env ->
      {:ok,
       %Tesla.Env{env | url: response_url, status: 200, headers: [{"link", link}], body: body}}
    end)
  end
end

# end of rel_me_test.exs
