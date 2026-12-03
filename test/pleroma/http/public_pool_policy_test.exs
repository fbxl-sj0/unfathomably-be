# Project: Unfathomably Backend
# File: public_pool_policy_test.exs
# Purpose:
#   Verify the HTTP public-address policy, including its isolated local-peer
#   exception and redirect behavior.
# Responsibilities:
#   - Prove that only explicitly configured dev/test peers and exact origins are exempt.
#   - Prove protected pools and redirected unlisted hosts remain public-only.
# This file intentionally does not contain:
#   Network services, federation fixtures, or application database setup.

defmodule Pleroma.HTTP.PublicPoolPolicyTest do
  use ExUnit.Case, async: true

  alias Pleroma.HTTP.PublicPoolPolicy

  test "allows an explicitly configured development federation peer" do
    options =
      PublicPoolPolicy.enforce(
        [pool: :federation],
        URI.parse("http://friendica-ref.test/followers/forum"),
        "dev",
        ["friendica-ref.test"]
      )

    assert options[:public_only] == false
  end

  test "allows an exact configured private federation origin in development and test" do
    for mix_env <- ["dev", "test"] do
      options =
        PublicPoolPolicy.enforce(
          [pool: :federation],
          URI.parse("http://pleroma-ref:4000/users/pat"),
          mix_env,
          ["http://pleroma-ref:4000"]
        )

      assert options[:public_only] == false
    end
  end

  test "allows explicitly configured HTTPS test origins without changing media policy" do
    for env <- ["dev", "test"],
        origin <- ["https://discourse-smoke", "https://discourse-smoke:8443"] do
      uri = URI.parse(origin <> "/ap/actor/category")
      assert PublicPoolPolicy.test_origin?(uri, env, [origin])

      assert PublicPoolPolicy.enforce([pool: :federation], uri, env, [origin])[:public_only] ==
               false

      for pool <- [:media, :rich_media] do
        assert PublicPoolPolicy.enforce([pool: pool], uri, env, [origin])[:public_only]
      end
    end
  end

  test "exact origins reject credentials, invalid ports, bare hosts and malformed configuration" do
    uri = URI.parse("https://discourse-smoke/ap/actor/category")

    for origin <- [
          nil,
          1,
          "discourse-smoke",
          "https://discourse-smoke:invalid",
          "https://discourse-smoke:0",
          "https://discourse-smoke:65536",
          "https://user@discourse-smoke",
          "https://discourse-smoke?query",
          "https://discourse-smoke#fragment",
          "https://discourse-smoke/private"
        ] do
      refute PublicPoolPolicy.test_origin?(uri, "test", [origin])
    end

    refute PublicPoolPolicy.test_origin?(URI.parse("https://user@discourse-smoke/a"), "test", [
             "https://discourse-smoke"
           ])

    refute PublicPoolPolicy.test_origin?(uri, "prod", ["https://discourse-smoke"])
    refute PublicPoolPolicy.test_origin?(uri, nil, ["https://discourse-smoke"])

    refute PublicPoolPolicy.test_origin?(URI.parse("https://discourse-smoke:8443/a"), "test", [
             "https://discourse-smoke"
           ])

    assert PublicPoolPolicy.test_origin?(uri, "test", [" https://DISCOURSE-smoke:443/ "])
  end

  test "HTTPS redirects outside the exact origin restore public-only policy" do
    options =
      PublicPoolPolicy.enforce(
        [pool: :federation],
        URI.parse("https://discourse-smoke/a"),
        "dev",
        ["https://discourse-smoke"]
      )

    refute options[:public_only]

    assert PublicPoolPolicy.enforce(options, URI.parse("https://127.0.0.1/a"), "dev", [
             "https://discourse-smoke"
           ])[:public_only]
  end

  test "keeps exact private origins restricted by scheme, host, port, path, and environment" do
    cases = [
      {"http://pleroma-ref:4001/users/pat", "dev", ["http://pleroma-ref:4000"]},
      {"http://other-ref:4000/users/pat", "dev", ["http://pleroma-ref:4000"]},
      {"https://pleroma-ref:4000/users/pat", "dev", ["http://pleroma-ref:4000"]},
      {"http://pleroma-ref:4000/users/pat", "prod", ["http://pleroma-ref:4000"]},
      {"http://pleroma-ref:4000/users/pat", "dev", ["http://pleroma-ref:4000/private"]}
    ]

    for {url, mix_env, origins} <- cases do
      options =
        PublicPoolPolicy.enforce(
          [pool: :federation, public_only: false],
          URI.parse(url),
          mix_env,
          origins
        )

      assert options[:public_only] == true
    end
  end

  test "keeps unlisted or non-test federation URLs public-only" do
    cases = [
      {"http://friendica-ref.test/followers/forum", "prod", ["friendica-ref.test"]},
      {"http://friendica-ref.test/followers/forum", "dev", ["other-ref.test"]},
      {"https://friendica-ref.test/followers/forum", "dev", ["friendica-ref.test"]},
      {"http://friendica-ref.test:8080/followers/forum", "dev", ["friendica-ref.test"]},
      {"http://127.0.0.1/followers/forum", "dev", ["127.0.0.1"]}
    ]

    for {url, mix_env, peers} <- cases do
      options =
        PublicPoolPolicy.enforce(
          [pool: :federation, public_only: false],
          URI.parse(url),
          mix_env,
          peers
        )

      assert options[:public_only] == true
    end
  end

  test "retains public-only policy for media pools" do
    for pool <- [:rich_media, :media] do
      options =
        PublicPoolPolicy.enforce(
          [pool: pool, public_only: false],
          URI.parse("http://friendica-ref.test/media"),
          "dev",
          ["friendica-ref.test"]
        )

      assert options[:public_only] == true
    end
  end

  test "reapplies public-only policy when a federation redirect leaves the allowlist" do
    initial_options =
      PublicPoolPolicy.enforce(
        [pool: :federation],
        URI.parse("http://friendica-ref.test/followers/forum"),
        "dev",
        ["friendica-ref.test"]
      )

    redirected_options =
      PublicPoolPolicy.enforce(
        initial_options,
        URI.parse("http://127.0.0.1/admin"),
        "dev",
        ["friendica-ref.test"]
      )

    assert redirected_options[:public_only] == true
  end

  test "does not change the explicitly selected default pool" do
    options = [pool: :default, public_only: false]

    assert PublicPoolPolicy.enforce(
             options,
             URI.parse("http://friendica-ref.test/followers/forum"),
             "dev",
             ["friendica-ref.test"]
           ) == options
  end
end

# end of public_pool_policy_test.exs
