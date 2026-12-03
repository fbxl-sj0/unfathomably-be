# Project: Unfathomably HTML safety
# File: html_scrubber_startup_test.exs
# Purpose: Reject incomplete runtime scrubber artifacts before serving requests.
# Covers startup failure and real filtering, not deployment or federation policy.

defmodule Pleroma.HTMLScrubberStartupTest do
  use ExUnit.Case, async: false

  import Mock

  alias Pleroma.HTML
  alias Pleroma.Utils

  test "an empty runtime source directory fails startup" do
    with_mock Utils, [:passthrough], compile_dir: fn _dir -> {:ok, [], []} end do
      assert_raise RuntimeError, ~r/no HTML scrubber modules found/, fn ->
        HTML.compile_scrubbers()
      end
    end
  end

  test "compiler failures remain fatal" do
    with_mock Utils, [:passthrough],
      compile_dir: fn _dir -> {:error, [:invalid_source], []} end do
      assert_raise RuntimeError, "Compiling scrubbers failed", fn ->
        HTML.compile_scrubbers()
      end
    end
  end

  test "the shipped scrubber compiles and removes active content" do
    assert :ok = HTML.compile_scrubbers()

    html = HTML.filter_tags(~s|<p>Hello</p><a href="javascript:alert(1)">link</a>|)
    assert html =~ "Hello"
    assert html =~ "link"
    refute html =~ "javascript:"
  end
end

# end of html_scrubber_startup_test.exs
