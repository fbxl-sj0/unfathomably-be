# Unfathomably HTTP retry timing tests
# File: retry_after_test.exs
# Purpose: Verify bounded Retry-After parsing and the existing Web Push API.
# Responsibilities: Exercise header forms, invalid input, dates, and finite delays.
# Does not contact a push provider or wait for real retry clocks.

defmodule Pleroma.HTTP.RetryAfterTest do
  use ExUnit.Case, async: true

  alias Pleroma.HTTP.RetryAfter
  alias Pleroma.Web.Push.RetryAfter, as: PushRetryAfter

  @now ~U[2026-10-09 06:00:00Z]

  test "accepts trimmed delay seconds and mixed-case header names" do
    assert RetryAfter.seconds([{"Retry-After", " 120 "}], @now) == 120
    assert RetryAfter.seconds([{"RETRY-AFTER", "2"}], @now) == 2
  end

  test "bounds zero and oversized retry delays" do
    assert RetryAfter.seconds([{"retry-after", "0"}], @now) == 1
    assert RetryAfter.seconds([{"retry-after", String.duplicate("9", 128)}], @now) == 86_400
  end

  test "rejects overlong header values before parsing them" do
    assert RetryAfter.seconds([{"retry-after", String.duplicate("9", 129)}], @now) == 60
  end

  test "compares an HTTP date against the supplied UTC clock" do
    assert RetryAfter.seconds([{"retry-after", "Fri, 09 Oct 2026 06:02:00 GMT"}], @now) == 120
  end

  test "keeps the obsolete HTTP date forms supported by the existing parser" do
    for date <- ["Friday, 09-Oct-26 06:02:00 GMT", "Fri Oct  9 06:02:00 2026"] do
      assert RetryAfter.seconds([{"retry-after", date}], @now) == 120
    end
  end

  test "keeps past dates finite rather than busy-looping" do
    assert RetryAfter.seconds([{"retry-after", "Fri, 09 Oct 2026 05:59:00 GMT"}], @now) == 1
  end

  test "uses the default for malformed headers and containers" do
    for headers <- [
          nil,
          "120",
          %{"retry-after" => "120"},
          [{"retry-after", nil}],
          [{"retry-after", "-3"}],
          [{"retry-after", "not a date"}]
        ] do
      assert RetryAfter.seconds(headers, @now) == 60
    end
  end

  test "keeps invalid UTF-8 header names and values local" do
    assert RetryAfter.seconds([{<<0xFF>>, "120"}], @now) == 60
    assert RetryAfter.seconds([{"retry-after", <<0xFF>>}], @now) == 60
    assert RetryAfter.seconds([{<<0xFF>>, "120"}, {"retry-after", "2"}], @now) == 2
  end

  test "preserves the Web Push caller API through shared parsing" do
    for headers <- [
          [],
          [{"retry-after", "120"}],
          [{"retry-after", "Fri, 09 Oct 2026 06:02:00 GMT"}],
          [{"retry-after", "0"}]
        ] do
      assert PushRetryAfter.seconds(headers, @now) == RetryAfter.seconds(headers, @now)
    end
  end
end

# end of retry_after_test.exs
